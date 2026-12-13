require "rails_helper"

# M11: the letter in the patient's account circle. M12 takes it from the display name too, so it must handle
# Vietnamese letters, in either Unicode form (a precomposed "Á", or "A" followed by a combining accent).
RSpec.describe AccountHelper, type: :helper do
  describe "#account_initial" do
    it "takes the first letter as a capital, Vietnamese ones included", :aggregate_failures do
      expect(helper.account_initial("an.nguyen")).to eq("A")
      expect(helper.account_initial("đức")).to eq("Đ")
      expect(helper.account_initial("ánh")).to eq("Á")
    end

    it "keeps a combining accent with its letter (NFD), instead of dropping it" do
      expect(helper.account_initial("ánh")).to eq("Á")
    end

    it "skips punctuation and takes a digit when it comes first", :aggregate_failures do
      expect(helper.account_initial("_minh")).to eq("M")
      expect(helper.account_initial("9lan")).to eq("9")
    end

    it "falls back to the first character when there is no letter or digit" do
      expect(helper.account_initial("__")).to eq("_")
    end
  end

  describe "#patient_short_name" do
    it "is the part of the email before \"@\" when no display name is set" do
      expect(helper.patient_short_name(build(:user, email_address: "an.nguyen@example.com"))).to eq("an.nguyen")
    end

    it "BR-065: is the display name when one is set" do
      expect(helper.patient_short_name(build(:user, display_name: "Ngọc Anh"))).to eq("Ngọc Anh")
    end
  end
end
