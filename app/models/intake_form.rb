# The patient's symptom form for one appointment (data-model.md, BR-040 to BR-045). It is sent once and never edited
# (ADR-0002 Deferred). The AI summary of it comes with the summary job (v0.2 PR 2).
class IntakeForm < ApplicationRecord
  SYMPTOM_STARTS = %w[today 1_3_days 4_7_days 1_4_weeks over_1_month].freeze # BR-041, intake_forms_symptom_start_check
  SEVERITIES = (1..10)       # BR-041
  LATE_NOTICE = 1.hour       # BR-042: sent less than 1 hour before the visit is "late"
  CUTOFF = 10.minutes        # BR-043: the form can be sent until 10 minutes before the visit
  LOCALES = %w[en vi].freeze # BR-073, intake_forms_locale_check

  # BR-054: a keyword rule in code, not AI. Each code (stored in red_flags, intake_forms_red_flags_check) has words in
  # English and Vietnamese, written without accents: the text is compared without its accents too (`plain`), because
  # patients often type Vietnamese without them ("kho tho").
  RED_FLAGS = {
    "chest_pain" => [ "chest pain", "pain in my chest", "chest tightness", "dau nguc", "tuc nguc" ],
    "trouble_breathing" => [ "trouble breathing", "shortness of breath", "short of breath", "can't breathe",
                             "cannot breathe", "kho tho", "ngop tho", "hut hoi" ],
    "fainting" => [ "faint", "fainted", "fainting", "passed out", "ngat", "xiu" ],
    "heavy_bleeding" => [ "heavy bleeding", "bleeding heavily", "a lot of blood", "chay mau nhieu", "mat mau nhieu",
                          "xuat huyet" ]
  }.freeze

  belongs_to :appointment

  store_accessor :answers, :main_symptom, :symptom_start, :severity, :current_medicines, :allergies, :other_notes

  # Answers come from a form as text; severity is kept as a number ("7" -> 7, "abc" -> nil, then invalid).
  def severity=(value)
    super(Integer(value.to_s, exception: false))
  end

  validates :main_symptom, presence: true, length: { maximum: 500 }
  validates :symptom_start, inclusion: { in: SYMPTOM_STARTS }
  validates :severity, inclusion: { in: SEVERITIES }
  validates :current_medicines, :allergies, length: { maximum: 500 }
  validates :other_notes, length: { maximum: 1000 }
  validates :locale, inclusion: { in: LOCALES }

  before_validation :find_red_flags, on: :create

  # Sends the form for the appointment (data-model.md, "Send the form"). Returns the form: persisted when sent,
  # otherwise not saved and with field errors, or with one error on :base that says why it cannot be sent.
  def self.submit(appointment:, answers:, locale:)
    new(appointment: appointment, locale: locale, **answers.to_h.symbolize_keys.slice(*stored_attributes[:answers])).tap(&:submit)
  end

  # Whether the patient can still send the form: the "Fill in the form" button uses it; submit checks it again under
  # the lock.
  def self.open_for?(appointment)
    appointment.booked? && !sent_for?(appointment) && before_cutoff?(appointment)
  end

  # Persisted only: `IntakeForm.new(appointment:)` also sets appointment.intake_form to the unsaved form (the automatic
  # inverse of has_one / belongs_to), and that one is not sent.
  def self.sent_for?(appointment)
    appointment.intake_form&.persisted? || false
  end

  def self.before_cutoff?(appointment)
    appointment.availability_slot.starts_at >= CUTOFF.from_now
  end

  def submit
    # The appointment row, the same lock as cancel!: a cancel and a send run one after the other, so a form is never
    # sent for an appointment cancelled a moment ago (BR-045). lock! reloads the row.
    appointment.with_lock do
      save if sendable?
    end
    persisted?
  rescue ActiveRecord::RecordNotUnique
    # Outside the transaction: two sends at the same moment, the unique index stopped the second one (BR-040).
    errors.add(:base, :already_sent)
    false
  end

  # BR-042. Computed from two stored times, never stored.
  def late?
    created_at > appointment.availability_slot.starts_at - LATE_NOTICE
  end

  private

  def sendable?
    if appointment.cancelled?
      errors.add(:base, :cancelled)
    elsif self.class.sent_for?(appointment)
      errors.add(:base, :already_sent)
    elsif !self.class.before_cutoff?(appointment)
      errors.add(:base, :too_late)
    end
    errors.empty?
  end

  def find_red_flags
    text = plain([ main_symptom, other_notes ].compact.join(" "))
    self.red_flags = RED_FLAGS.select { |_code, words| words.any? { |word| text.match?(/\b#{Regexp.escape(word)}\b/) } }.keys
  end

  # "Khó thở" -> "kho tho": lower case, accents removed (đ has no accent to remove, so it is swapped by hand).
  def plain(text)
    text.unicode_normalize(:nfd).gsub(/\p{Mn}/, "").tr("đĐ", "dD").downcase
  end
end
