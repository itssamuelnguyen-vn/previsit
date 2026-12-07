class RegistrationsMailer < ApplicationMailer
  # BR-007: a new account confirms its email with a signed, single-use token.
  def confirmation(user)
    @token = user.generate_token_for(:email_confirmation)
    mail to: user.email_address, subject: subject_in_both_languages("registrations_mailer.confirmation.subject")
  end

  # BR-007: sign up with an email that already has an account. Only the owner of the inbox learns it.
  def already_registered(user)
    mail to: user.email_address, subject: subject_in_both_languages("registrations_mailer.already_registered.subject")
  end
end
