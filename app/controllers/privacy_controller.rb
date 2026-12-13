# The short privacy page (v1.0 M9): what the demo stores, who processes it, the cookies, and for how long. Public,
# like the home page. A full privacy notice is in the PRD "Later" list (needed before any real data).
class PrivacyController < ApplicationController
  allow_unauthenticated_access only: :show
  skip_after_action :verify_authorized # Public page, nothing to authorize.
  # Public page, but the header still shows who is signed in.
  before_action :resume_session, only: :show

  def show
  end
end
