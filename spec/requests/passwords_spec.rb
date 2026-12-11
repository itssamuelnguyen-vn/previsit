require "rails_helper"

RSpec.describe "Passwords", type: :request do
  describe "PATCH /passwords/:token" do
    describe "BR-008: a password reset proves the email, so it confirms the account" do
      let(:user) { create(:user, :unconfirmed) }

      it "confirms an unconfirmed account after a successful reset", :aggregate_failures do
        # TEST FIXTURE ONLY — not a real secret
        patch password_path(user.password_reset_token), params: { password: "new-password1", password_confirmation: "new-password1" }

        expect(response).to redirect_to(new_session_path)
        expect(user.reload).to be_confirmed
      end
    end

    describe "BR-006: the new password follows the sign-up rules" do
      let(:user) { create(:user) }

      def reset_to(password)
        patch password_path(user.password_reset_token, locale: :vi), params: { password: password, password_confirmation: password }
      end

      it "refuses a common password, whatever its letter case, and says why", :aggregate_failures do
        expect { reset_to("PassWord123") }.not_to(change { user.reload.password_digest })

        follow_redirect!
        expect(response.body).to include("Mật khẩu này quá phổ biến, rất dễ bị đoán. Bạn hãy chọn mật khẩu khác.")
      end

      it "refuses a password of only spaces, and says why", :aggregate_failures do
        expect { reset_to(" " * 10) }.not_to(change { user.reload.password_digest })

        follow_redirect!
        expect(response.body).to include("Mật khẩu không thể chỉ có khoảng trắng.")
      end

      it "says the passwords do not match when they differ" do
        patch password_path(user.password_reset_token, locale: :vi), params: { password: "new-password1", password_confirmation: "other-password1" }

        follow_redirect!
        expect(response.body).to include("Mật khẩu nhập lại không khớp. Vui lòng nhập lại cả hai ô.")
      end
    end
  end
end
