# Development: emails are written to tmp/mails/<address> (config/environments/development.rb).
# The body is base64 and several emails to one address share a file, so this task decodes the last one.
namespace :mails do
  desc "Print the last email sent to ADDRESS in development (bin/rails mails:last ADDRESS=someone@example.com)"
  task last: :environment do
    address = ENV.fetch("ADDRESS") { abort "Usage: bin/rails mails:last ADDRESS=someone@example.com" }
    path = Rails.root.join("tmp/mails", address)
    abort "No email for #{address} in tmp/mails" unless path.exist?

    mail = Mail.new(path.read.split(/\r?\n\r?\n(?=Date: )/).last)
    puts "Date:    #{mail.date}", "Subject: #{mail.subject}", "", (mail.text_part || mail).decoded
  end
end
