class SessionsController < ApplicationController
  allow_unauthenticated_access only: %i[ new create ]
  skip_after_action :verify_authorized # Sign in and sign out: authentication, not authorization.
  rate_limit to: 10, within: 3.minutes, only: :create, with: -> { redirect_to new_session_path, alert: t("rate_limit.try_again_later") }

  def new
  end

  def create
    if user = User.authenticate_by(params.permit(:email_address, :password))
      if user.confirmed?
        start_new_session_for user
        redirect_to after_authentication_url
      else
        # BR-008: only someone who knows the password gets here, so this reveals nothing to others.
        RegistrationsMailer.deliver_later_once(:confirmation, user)
        redirect_to check_email_registration_path, status: :see_other
      end
    else
      # Render, not redirect, so the email stays in the field (the password field is never filled again).
      flash.now[:alert] = t(".invalid")
      render :new, status: :unprocessable_content
    end
  end

  def destroy
    terminate_session
    redirect_to new_session_path, status: :see_other
  end
end
