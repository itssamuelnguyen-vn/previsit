require "rails_helper"

RSpec.describe PasswordsMailer, type: :mailer do
  describe "BR-072: password reset email in both languages" do
    let(:user) { create(:user, email_address: "patient@example.com") }
    let(:mail) { I18n.with_locale(:en) { described_class.reset(user).message } }
    let(:text) { mail.text_part.body.decoded }

    it "has the subject and the text in Vietnamese, then English", :aggregate_failures do
      expect(mail.subject).to eq("Đặt lại mật khẩu / Reset your password")
      expect(text.index("Bạn có thể đặt lại mật khẩu")).to be < text.index("You can reset your password")
    end

    it "keeps the locale of the page in the link" do
      expect(text).to match(%r{http://example\.com/en/passwords/\S+/edit})
    end
  end
end
