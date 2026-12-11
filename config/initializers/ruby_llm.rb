# The LLM behind the AI pre-visit summary (F-05, ADR-0007). Only VisitSummaryWriter uses it.
RubyLLM.configure do |config|
  # Production: the GEMINI_API_KEY environment variable, set on the host (ADR-0008); never in Git, not even encrypted.
  # Development: config/credentials/development.yml.enc, which Rails reads instead of config/credentials.yml.enc when
  # it exists. Each developer creates it; it is not in Git (docs/release.md, "Credentials"). CI and specs have no
  # key: they never call the LLM.
  config.gemini_api_key = ENV["GEMINI_API_KEY"].presence || Rails.application.credentials.dig(:gemini, :api_key)

  # BR-052: SummarizeIntakeFormJob does the retrying (at most 4 calls per summary). The gem's own retries are off,
  # or each of those calls could become 4 more and use up the free tier's quota.
  config.max_retries = 0
  config.request_timeout = 30

  # BR-061: never write the patient's answers or the summary to a log. :debug logs whole requests and responses,
  # and a provider's error message can quote the request, so it is redacted ("gemini returned HTTP 429").
  config.log_level = :warn
  config.redact_error_messages = true
end

# No key is not a reason to stop the app: the nightly demo reset runs rake in production and needs no key. Each
# summary then fails with not_configured, which the doctor's page explains (BR-052); this warning says why at boot.
if Rails.env.production? && RubyLLM.config.gemini_api_key.blank?
  Rails.application.config.after_initialize do
    Rails.logger.warn("GEMINI_API_KEY is not set: every AI summary will fail with not_configured")
  end
end
