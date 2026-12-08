# BR-007, ADR-0005: the link in the confirmation email opens a page with a button.
# GET only shows the page (mail scanners open links); PATCH confirms.
class ConfirmationsController < ApplicationController
  allow_unauthenticated_access
  skip_after_action :verify_authorized # Email confirmation: public, the token proves the user.
  before_action :set_user_by_token

  def show
  end

  def update
    @user.confirm!
    redirect_to new_session_path, notice: t(".success")
  end

  private

  def set_user_by_token
    @user = User.find_by_token_for!(:email_confirmation, params[:token])
  rescue ActiveSupport::MessageVerifier::InvalidSignature, ActiveRecord::RecordNotFound
    # Wrong, expired or already used token, or the account no longer exists.
    redirect_to new_session_path, alert: t("confirmations.invalid_token")
  end
end
