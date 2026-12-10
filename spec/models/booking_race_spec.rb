require "rails_helper"

# Races with real concurrency: two threads, each with its own database connection, run the real code at the same
# moment (data-model.md, "Book a slot" and "Delete a slot").
#
# Every other spec runs inside one transaction that is rolled back, and Rails then shares that one connection with
# every thread, so a row lock could never block anything. Here transactional tests are off: rows are committed, each
# thread has its own connection, and the after hook deletes the rows.
#
# The order is fixed, not left to chance: the first thread stops while it holds the slot lock, the second thread
# starts, and the spec waits until PostgreSQL reports a query waiting for a lock before the first thread goes on.
RSpec.describe "Booking races (real threads)", type: :model do
  self.use_transactional_tests = false

  after { [ Appointment, AvailabilitySlot, DoctorProfile, Session, User ].each(&:delete_all) }

  let(:slot) { create(:availability_slot) }
  let(:patient) { create(:user) }

  TIMEOUT = 5 # seconds; a broken lock order fails the spec instead of hanging CI

  def in_thread(&block)
    Thread.new { ActiveRecord::Base.connection_pool.with_connection(&block) }
  end

  # Makes `object.method_name` stop once it is called, until the returned gate is opened.
  def pause_on(object, method_name)
    reached = Queue.new
    gate = Queue.new
    allow(object).to receive(method_name).and_wrap_original do |original, *args, **kwargs|
      reached << true
      gate.pop(timeout: TIMEOUT)
      original.call(*args, **kwargs)
    end
    [ reached, gate ]
  end

  def wait_for(queue) = queue.pop(timeout: TIMEOUT) || raise("the first thread never got the lock")

  def wait_until_a_query_waits_for_a_lock
    sql = "SELECT count(*) FROM pg_stat_activity WHERE datname = current_database() AND wait_event_type = 'Lock'"
    deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + TIMEOUT
    until ActiveRecord::Base.connection.select_value(sql).positive?
      raise "the second thread never waited for the lock" if Process.clock_gettime(Process::CLOCK_MONOTONIC) > deadline

      sleep 0.01
    end
  end

  def finish(*threads) = threads.map { |thread| thread.join(TIMEOUT)&.value || raise("a thread did not finish") }

  def soft_delete(slot)
    slot.soft_delete!
    :deleted
  rescue AvailabilitySlot::HasBooking
    :refused
  end

  describe "BR-013: a doctor deletes a slot while a patient books it" do
    it "refuses the delete when the booking takes the slot lock first", :aggregate_failures do
      # Booking locks the slot, then stops before it locks the patient: it holds the slot lock.
      reached, gate = pause_on(patient, :lock!)
      booking = in_thread { Appointment.book(slot: AvailabilitySlot.find(slot.id), patient: patient) }
      wait_for(reached)

      deleting = in_thread { soft_delete(AvailabilitySlot.find(slot.id)) }
      wait_until_a_query_waits_for_a_lock
      gate << true

      appointment, delete_result = finish(booking, deleting)
      expect(appointment).to be_persisted
      expect(delete_result).to eq(:refused)
      expect(slot.reload).not_to be_deleted
    end

    it "refuses the booking when the delete takes the slot lock first", :aggregate_failures do
      # The delete locks the slot, then stops just before it writes deleted_at.
      deleting_slot = AvailabilitySlot.find(slot.id)
      reached, gate = pause_on(deleting_slot, :update!)
      deleting = in_thread { soft_delete(deleting_slot) }
      wait_for(reached)

      booking = in_thread { Appointment.book(slot: AvailabilitySlot.find(slot.id), patient: patient) }
      wait_until_a_query_waits_for_a_lock
      gate << true

      delete_result, appointment = finish(deleting, booking)
      expect(delete_result).to eq(:deleted)
      expect(appointment).not_to be_persisted
      expect(appointment.errors.first.message).to eq("This time is no longer available. Please choose another time.")
      expect(Appointment.count).to eq(0)
    end
  end

  describe "BR-020: two patients book the same slot" do
    it "books it once and tells the second patient", :aggregate_failures do
      first_patient = create(:user)
      reached, gate = pause_on(first_patient, :lock!)
      first = in_thread { Appointment.book(slot: AvailabilitySlot.find(slot.id), patient: first_patient) }
      wait_for(reached)

      second = in_thread { Appointment.book(slot: AvailabilitySlot.find(slot.id), patient: patient) }
      wait_until_a_query_waits_for_a_lock
      gate << true

      first_appointment, second_appointment = finish(first, second)
      expect(first_appointment).to be_persisted
      expect(second_appointment).not_to be_persisted
      expect(second_appointment.errors.first.message)
        .to eq("This time slot was just booked by someone else. Please choose another time.")
      expect(Appointment.booked.where(availability_slot: slot).count).to eq(1)
    end
  end
end
