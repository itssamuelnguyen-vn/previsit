require "rails_helper"

RSpec.describe "db/seeds.rb" do
  def load_seeds
    expect { load Rails.root.join("db/seeds.rb") }.to output(/Seeds:/).to_stdout
  end

  describe "BR-002 / BR-008: demo accounts can sign in at once" do
    it "creates 3 doctors with profiles and 2 patients, all confirmed", :aggregate_failures do
      load_seeds

      expect(User.doctor.count).to eq(3)
      expect(User.patient.count).to eq(2)
      expect(DoctorProfile.count).to eq(3)
      expect(User.where(confirmed_at: nil)).to be_empty
    end
  end
end
