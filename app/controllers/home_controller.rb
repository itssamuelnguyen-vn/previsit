class HomeController < ApplicationController
  allow_unauthenticated_access only: :index
  # Public page, but we still want Current.user when the visitor is signed in.
  before_action :resume_session, only: :index

  def index
  end
end
