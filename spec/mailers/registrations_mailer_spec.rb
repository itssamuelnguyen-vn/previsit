require "rails_helper"

RSpec.describe RegistrationsMailer, type: :mailer do
  # Mails are built in the locale of the page where the action started (the job restores it).
  def build_mail(action, user, locale: :vi)
    I18n.with_locale(locale) { described_class.public_send(action, user).message }
  end

  describe "BR-007: confirmation email for a new account" do
    let(:user) { create(:user, :unconfirmed, email_address: "new@example.com") }
    let(:mail) { build_mail(:confirmation, user) }
    let(:text) { mail.text_part.body.decoded }

    it "goes to the new account from the PreVisit address", :aggregate_failures do
      expect(mail.to).to eq([ "new@example.com" ])
      expect(mail.from).to eq([ "no-reply@mail.previsit.io.vn" ]) # ADR-0009: the sending subdomain, never a personal address
    end

    it "has the subject in Vietnamese, then English" do
      expect(mail.subject).to eq("Xác nhận tài khoản PreVisit / Confirm your PreVisit account")
    end

    it "links to a confirmation page in the locale of the sign-up page, with a token for this user", :aggregate_failures do
      link = text[%r{http://example\.com/vi/confirmations/\S+}]

      expect(link).to be_present
      token = link.split("/confirmations/").last
      expect(User.find_by_token_for(:email_confirmation, token)).to eq(user)
    end

    it "BR-072: has the Vietnamese text before the English text", :aggregate_failures do
      vietnamese = text.index("Cảm ơn bạn đã đăng ký tài khoản bệnh nhân tại PreVisit.")
      english = text.index("Thanks for signing up for a PreVisit patient account.")

      expect(vietnamese).to be_present
      expect(english).to be_present
      expect(vietnamese).to be < english
    end
  end

  describe "BR-007: notice for an email that already has an account" do
    let(:user) { create(:user, email_address: "taken@example.com") }
    let(:mail) { build_mail(:already_registered, user, locale: :en) }
    let(:text) { mail.text_part.body.decoded }

    it "goes to the existing account, in Vietnamese and English", :aggregate_failures do
      expect(mail.to).to eq([ "taken@example.com" ])
      expect(mail.subject).to eq("Có người vừa đăng ký bằng email của bạn / Someone tried to sign up with your email")
    end

    it "links to sign in and to reset the password, and has no confirmation link", :aggregate_failures do
      expect(text).to include("http://example.com/en/session/new")
      expect(text).to include("http://example.com/en/passwords/new")
      expect(text).not_to include("/confirmations/")
    end
  end
end
