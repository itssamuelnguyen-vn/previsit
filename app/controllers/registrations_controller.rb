class RegistrationsController < ApplicationController
  allow_unauthenticated_access only: %i[ new create ]
  rate_limit to: 10, within: 3.minutes, only: :create, with: -> { redirect_to new_registration_path, alert: t("rate_limit.try_again_later") }

  def new
    @user = User.new
  end

  def create
    # BR-002: the role never comes from the form. Everyone who signs up is a patient.
    @user = User.new(registration_params.merge(role: :patient))

    if @user.save
      start_new_session_for @user
      redirect_to root_path, notice: t(".success")
    else
      render :new, status: :unprocessable_content
    end
  rescue ActiveRecord::RecordNotUnique
    # Two sign ups with the same email at the same time: the validation passes for both,
    # and the unique index on users.email_address stops the second one (BR-006).
    @user.errors.add(:email_address, :taken)
    render :new, status: :unprocessable_content
  end

  private

  # Only these keys are read. A "role" sent by the browser is dropped here (BR-002).
  def registration_params
    params.expect(user: [ :email_address, :password, :password_confirmation ])
  end
end
