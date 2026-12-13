class PasswordsController < ApplicationController
  allow_unauthenticated_access
  skip_after_action :verify_authorized # Password reset: public, the token proves the user.
  before_action :set_user_by_token, only: %i[ edit update ]
  rate_limit to: 10, within: 3.minutes, only: :create, with: -> { redirect_to new_password_path, alert: t("rate_limit.try_again_later") }

  def new
  end

  def create
    if user = User.find_by(email_address: params[:email_address])
      PasswordsMailer.deliver_later_once(:reset, user)
    end

    redirect_to new_session_path, notice: t(".sent")
  end

  def edit
  end

  def update
    if @user.update(params.permit(:password, :password_confirmation))
      @user.sessions.destroy_all
      # BR-008: the reset link proves the user reads this inbox.
      @user.confirm! unless @user.confirmed?
      redirect_to new_session_path, notice: t(".success")
    else
      # The model's own message (too short, too common, only spaces, or not the same twice), in the page's language.
      redirect_to edit_password_path(params[:token]), alert: @user.errors.first.message
    end
  end

  private
    def set_user_by_token
      @user = User.find_by_password_reset_token!(params[:token])
    rescue ActiveSupport::MessageVerifier::InvalidSignature
      redirect_to new_password_path, alert: t("passwords.invalid_token")
    end
end
