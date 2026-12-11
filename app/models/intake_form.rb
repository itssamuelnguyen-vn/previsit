# The patient's symptom form for one appointment (data-model.md, BR-040 to BR-045). It is sent once and never edited
# (ADR-0002 Deferred). The AI summary of it comes with the summary job (v0.2 PR 2).
class IntakeForm < ApplicationRecord
  SYMPTOM_STARTS = %w[today 1_3_days 4_7_days 1_4_weeks over_1_month].freeze # BR-041, intake_forms_symptom_start_check
  SEVERITIES = (1..10)       # BR-041
  LATE_NOTICE = 1.hour       # BR-042: sent less than 1 hour before the visit is "late"
  CUTOFF = 10.minutes        # BR-043: the form can be sent until 10 minutes before the visit
  LOCALES = %w[en vi].freeze # BR-073, intake_forms_locale_check

  # BR-054: a keyword rule in code, not AI. Each code (stored in red_flags, intake_forms_red_flags_check) has phrases in
  # English and in Vietnamese **with accents**; the plain form ("kho tho") is made from them when a patient types
  # without accents. Matching is by whole words (see same_word?), so "ngạt" (blocked nose) is not "ngất" (fainting).
  RED_FLAGS = {
    "chest_pain" => [ "chest pain", "pain in my chest", "chest tightness", "đau ngực", "tức ngực" ],
    "trouble_breathing" => [ "trouble breathing", "shortness of breath", "short of breath", "can't breathe",
                             "cannot breathe", "khó thở", "ngộp thở", "hụt hơi" ],
    "fainting" => [ "faint", "fainted", "fainting", "passed out", "ngất", "xỉu" ],
    "heavy_bleeding" => [ "heavy bleeding", "bleeding heavily", "a lot of blood", "chảy máu nhiều", "mất máu nhiều",
                          "xuất huyết" ]
  }.freeze

  belongs_to :appointment
  # BR-057: one summary per form (index_visit_summaries_on_intake_form_id). Forms are never deleted.
  has_one :visit_summary, dependent: :restrict_with_exception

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
      next unless sendable? && save

      # BR-050: the pending summary in the same transaction as the form; the job is enqueued after the commit
      # (SummarizeIntakeFormJob.enqueue_after_transaction_commit).
      summary = create_visit_summary!
      SummarizeIntakeFormJob.perform_later(summary.id)
    end
    persisted?
  rescue ActiveRecord::RecordNotUnique
    # Outside the transaction: two sends at the same moment, the unique index stopped the second one (BR-040).
    errors.add(:base, :already_sent)
    false
  end

  # BR-053: the first line of the pre-visit summary, made by code from the structured answers, never by the AI
  # (owner's choice, 2026-12-11), so it is exact and costs nothing. "Sore throat · started: 1–3 days ago · severity:
  # 3/10 · medicines: not given · allergies: penicillin". In the form's language (BR-073), whatever the reader's. An
  # empty optional answer says "not given": leaving it out could read as "none".
  def digest
    I18n.with_locale(locale) do
      [ main_symptom.to_s.squish,
        digest_part(:symptom_start, I18n.t("symptom_starts.#{symptom_start}").downcase_first),
        digest_part(:severity, severity),
        digest_part(:current_medicines, current_medicines),
        digest_part(:allergies, allergies) ].join(" · ")
    end
  end

  # The patient's own words (the form's other_notes, "In your own words"), the only text the AI reads (BR-055).
  def story = other_notes.to_s.strip

  # BR-042. Computed from two stored times, never stored.
  def late?
    created_at > appointment.availability_slot.starts_at - LATE_NOTICE
  end

  private

  def digest_part(key, value)
    I18n.t("intake_forms.digest.#{key}", value: value.to_s.squish.presence || I18n.t("intake_forms.digest.not_given"))
  end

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

  # Known limits (business-rules.md, BR-054): negation is not understood ("Không đau ngực" is flagged: a false alarm is
  # safer than a missed one), and a word typed without accents can be several words ("ngat" is "ngạt" or "ngất"), so
  # it is flagged too.
  def find_red_flags
    words = words_of([ main_symptom, other_notes ].compact.join(" "))
    self.red_flags = RED_FLAGS.select { |_code, phrases| phrases.any? { |phrase| contains_phrase?(words, words_of(phrase)) } }.keys
  end

  # The phrase's words, one after another, somewhere in the text.
  def contains_phrase?(words, phrase)
    words.each_cons(phrase.size).any? { |window| window.zip(phrase).all? { |word, keyword| same_word?(word, keyword) } }
  end

  # A word typed with any accent (or đ) must equal the keyword with its accents; a word typed with no accent at all
  # must equal the keyword's plain form. "ngạt" vs "ngất": different. "ngat" vs "ngất": the same.
  def same_word?(word, keyword)
    plain(word) == word ? word == plain(keyword) : word == keyword
  end

  # Lower-case words, letters and digits only. NFC first: some keyboards send an accent as a separate mark (NFD).
  # A curly apostrophe (phones) becomes a straight one, so "can’t" is "can't".
  def words_of(text)
    text.unicode_normalize(:nfc).downcase.tr("’", "'").scan(/[\p{L}\p{M}\p{N}']+/)
  end

  # "khó" -> "kho", "đau" -> "dau": accents removed (đ has no accent to remove, so it is swapped by hand).
  def plain(word)
    word.unicode_normalize(:nfd).gsub(/\p{Mn}/, "").tr("đ", "d").unicode_normalize(:nfc)
  end
end
