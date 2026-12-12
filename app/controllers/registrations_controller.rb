class RegistrationsController < ApplicationController
  allow_unauthenticated_access only: %i[ new create check_email ]
  skip_after_action :verify_authorized # Sign up: public.
  rate_limit to: 10, within: 3.minutes, only: :create, with: -> { redirect_to new_registration_path, alert: t("rate_limit.try_again_later") }
  # BR-007: at most 5 attempts per hour for one email, so nobody can flood one inbox with notices.
  rate_limit to: 5, within: 1.hour, only: :create, name: "per-email",
             by: -> { params.dig(:user, :email_address).to_s.strip.downcase },
             with: -> { redirect_to new_registration_path, alert: t("rate_limit.try_again_later") }

  def new
    @user = User.new
  end

  # BR-007, ADR-0005: a new email and an existing email give the same response (303 to the
  # check-email page). Only the email sent to that address is different.
  def create
    # Assigning the password runs bcrypt here, for both branches, so they take about the same time.
    # BR-002: the role never comes from the form.
    @user = User.new(registration_params.merge(role: :patient))
    return render(:new, status: :unprocessable_content) unless @user.valid?

    if (existing_user = User.find_by(email_address: @user.email_address))
      RegistrationsMailer.deliver_later_once(:already_registered, existing_user)
    else
      @user.save!
      RegistrationsMailer.deliver_later_once(:confirmation, @user)
    end

    redirect_to check_email_registration_path, status: :see_other
  rescue ActiveRecord::RecordNotUnique
    # A parallel sign up created the account between find_by and save!: treat it as existing.
    RegistrationsMailer.deliver_later_once(:already_registered, User.find_by!(email_address: @user.email_address))
    redirect_to check_email_registration_path, status: :see_other
  end

  def check_email
  end

  private

  # Only these keys are read. A "role" sent by the browser is dropped here (BR-002).
  def registration_params
    params.expect(user: [ :email_address, :password, :password_confirmation ])
  end
end
