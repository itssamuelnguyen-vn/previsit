# The LLM behind the AI pre-visit summary (F-05, ADR-0007). Only VisitSummaryWriter uses it.
RubyLLM.configure do |config|
  # Development: config/credentials/development.yml.enc, which Rails reads instead of config/credentials.yml.enc when
  # it exists. Each developer creates it; it is not in Git (docs/release.md, "Credentials"). Production: decided at
  # v1.0. CI and specs have no key: they never call the LLM.
  config.gemini_api_key = Rails.application.credentials.dig(:gemini, :api_key)

  # BR-052: SummarizeIntakeFormJob does the retrying (at most 4 calls per summary). The gem's own retries are off,
  # or each of those calls could become 4 more and use up the free tier's quota.
  config.max_retries = 0
  config.request_timeout = 30

  # BR-061: never write the patient's answers or the summary to a log. :debug logs whole requests and responses,
  # and a provider's error message can quote the request, so it is redacted ("gemini returned HTTP 429").
  config.log_level = :warn
  config.redact_error_messages = true
end
