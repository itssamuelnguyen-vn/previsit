# The demo patients that db/seeds.rb creates (BR-065). One list, read by the seeds and by User#demo_account?, so the
# accounts that are locked are exactly the ones the seeds made. Every visitor shares them ("Try as a patient"), so
# their display name is read-only: a visitor cannot put a name there for the next visitor to see.
#
# Found by exact email, never by "@example.com": anyone can sign up with an address like that (BR-007 sends it a
# confirmation link, the confirming is not needed to sign up). The seeds create these emails in the same transaction as
# the nightly reset (BR-064), and the unique index on email_address keeps a stranger from taking one.
module DemoAccounts
  PATIENTS = {
    "patient1@example.com" => "Ngọc Anh (demo)",
    "patient2@example.com" => "Minh Khôi (demo)"
  }.freeze

  def self.include?(email_address)
    PATIENTS.key?(email_address)
  end
end
