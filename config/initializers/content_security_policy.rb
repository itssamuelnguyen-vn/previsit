# Be sure to restart your server when you modify this file.

# Content-Security-Policy, enforced (not report-only). Everything the app loads comes from its own origin: the
# Tailwind build, the self-hosted Be Vietnam Pro fonts, the importmap's JavaScript and the icons. Nothing comes from
# another site, so every source is 'self'. See https://guides.rubyonrails.org/security.html#content-security-policy-header
#
# The static error pages (public/404.html, 500.html, ...) keep their CSS in one inline <style>, so they work with no
# asset pipeline. Opened directly they get no CSP header (ShowExceptions is outside the CSP middleware). But when a
# Turbo visit or form gets an error response, Turbo's ErrorRenderer puts the error page into the current document,
# which keeps the CSP of the first page: a <style> with no nonce would be blocked and the page shown unstyled. Each
# <style> is allowed by the SHA-256 of its exact text, read from the files at boot, so an edited page stays allowed.
error_page_style_hashes = Rails.public_path.glob("*.html").flat_map { |page| page.read.scan(%r{<style>(.*?)</style>}m) }
  .flatten.uniq.map { |css| "sha256-#{Digest::SHA256.base64digest(css)}" }.freeze

Rails.application.configure do
  config.content_security_policy do |policy|
    policy.default_src :self
    policy.script_src :self
    policy.style_src :self, *error_page_style_hashes
    policy.font_src :self
    policy.img_src :self
    policy.connect_src :self
    policy.object_src :none
    policy.base_uri :self
    # Forms may only send to this app (a form injected into a page cannot post a password to another site).
    policy.form_action :self
    # No page may be shown inside a frame on another site (clickjacking).
    policy.frame_ancestors :none
  end

  # The nonce lets the importmap's inline scripts run, and Turbo's progress bar <style> (Turbo reads it from the
  # csp-nonce meta tag). It is made once per session and kept in the session, so it stays the same on every page:
  # Turbo Drive keeps the first page's document, and the browser keeps that document's CSP header, while Turbo takes
  # the nonce from each new page's meta tag. A nonce that changed on every request would block the progress bar from
  # the second page on.
  #
  # Not the session id (the Rails default): Rack creates the id only when something writes to the session, so a first
  # visit with no cookie got an empty nonce ('nonce-'), and the importmap would not run. Writing the nonce creates
  # the session, so every visitor gets the session cookie on the first page (an essential cookie with no personal
  # data, docs/business-rules.md BR-063). It also keeps the session id out of the HTML.
  config.content_security_policy_nonce_generator = ->(request) { request.session[:csp_nonce] ||= SecureRandom.base64(16) }
  config.content_security_policy_nonce_directives = %w[script-src style-src]
end
