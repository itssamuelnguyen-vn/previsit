class HomeController < ApplicationController
  allow_unauthenticated_access only: :index
  skip_after_action :verify_authorized # Public page, nothing to authorize.
  # Public page, but we still want Current.user when the visitor is signed in.
  before_action :resume_session, only: :index

  def index
  end
end
