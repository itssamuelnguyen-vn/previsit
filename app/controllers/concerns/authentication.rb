module Authentication
  extend ActiveSupport::Concern

  included do
    before_action :require_authentication
    helper_method :authenticated?
  end

  class_methods do
    def allow_unauthenticated_access(**options)
      skip_before_action :require_authentication, **options
    end
  end

  private
    def authenticated?
      resume_session
    end

    def require_authentication
      resume_session || request_authentication
    end

    def resume_session
      Current.session ||= find_session_by_cookie
    end

    def find_session_by_cookie
      Session.find_by(id: cookies.signed[:session_id]) if cookies.signed[:session_id]
    end

    def request_authentication
      session[:return_to_after_authenticating] = request.url
      redirect_to new_session_path
    end

    # The page that asked for sign in, if it is a page of this app; otherwise the start page for the role.
    def after_authentication_url
      internal_path(session.delete(:return_to_after_authenticating)) || start_page_after_sign_in
    end

    # A doctor works on the Schedule page; a patient on My appointments (not the page that explains the app). The
    # locale is the sign-in page's (default_url_options), so /vi/session leads to /vi/schedule.
    def start_page_after_sign_in
      Current.user.doctor? ? availability_slots_url : appointments_url
    end

    # Open redirect guard. request_authentication stores request.url, and its host comes from the Host or
    # X-Forwarded-Host header, which a client can forge. Only a URL on this host is accepted, and only its path and
    # query are returned, so the redirect can never point to another site. Anything else gives nil.
    def internal_path(url)
      uri = URI.parse(url.to_s)
      return unless uri.host.nil? || uri.host == request.host

      path = uri.path.to_s
      return unless path.start_with?("/") && !path.start_with?("//")

      uri.query ? "#{path}?#{uri.query}" : path
    rescue URI::InvalidURIError
      nil
    end

    def start_new_session_for(user)
      user.sessions.create!(user_agent: request.user_agent, ip_address: request.remote_ip).tap do |session|
        Current.session = session
        cookies.signed.permanent[:session_id] = { value: session.id, httponly: true, same_site: :lax }
      end
    end

    def terminate_session
      Current.session.destroy
      cookies.delete(:session_id)
    end
end
