class PasswordsMailer < ApplicationMailer
  def reset(user)
    @user = user
    mail to: user.email_address, subject: subject_in_both_languages("passwords_mailer.reset.subject")
  end
end
