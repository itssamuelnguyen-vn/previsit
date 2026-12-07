class PasswordsMailer < ApplicationMailer
  def reset(user)
    @user = user
    # The subject comes from passwords_mailer.reset.subject in config/locales.
    mail to: user.email_address
  end
end
