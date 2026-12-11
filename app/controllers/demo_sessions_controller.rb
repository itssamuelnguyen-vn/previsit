# One-click demo sign in (owner's plan, 2026-12-10): the visitor becomes the seeded demo patient or doctor. The route
# exists only while config.x.demo_login is on (config/routes.rb); this controller checks the flag again.
#
# The two accounts are fixed here, never taken from a parameter, so this can never sign in anyone else. The data is
# fake (BR-060); anyone can act as these accounts while the flag is on.
class DemoSessionsController < ApplicationController
  ACCOUNTS = { "patient" => "patient1@example.com", "doctor" => "doctor1@example.com" }.freeze

  allow_unauthenticated_access
  skip_after_action :verify_authorized # signing in: authentication, not authorization
  rate_limit to: 10, within: 3.minutes, with: -> { redirect_to new_session_path, alert: t("rate_limit.try_again_later") }

  def create
    raise ActionController::RoutingError, "demo sign in is off" unless Rails.configuration.x.demo_login

    user = User.find_by(email_address: ACCOUNTS.fetch(params[:role]))
    return redirect_to new_session_path, alert: t(".not_seeded"), status: :see_other unless user

    terminate_session if resume_session # switching roles: the old session ends
    start_new_session_for user
    redirect_to start_page_after_sign_in, status: :see_other
  end
end
