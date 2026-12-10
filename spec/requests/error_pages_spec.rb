require "rails_helper"

# public/404.html, 422.html and 500.html are static: Rails serves them when it cannot render a page,
# so they cannot use the layout, i18n or the asset pipeline. They carry both languages (BR-070).
RSpec.describe "Static error pages", type: :request do
  {
    404 => [ "Page not found", "Không tìm thấy trang" ],
    422 => [ "We couldn't send your request", "Chưa gửi được yêu cầu của bạn" ],
    500 => [ "Something went wrong", "Đã có lỗi xảy ra" ]
  }.each do |code, (english, vietnamese)|
    describe "#{code}.html" do
      let(:page) { Nokogiri::HTML(Rails.public_path.join("#{code}.html").read) }

      it "has the English and the Vietnamese text, each marked with its language", :aggregate_failures do
        expect(page.at_css('section[lang="en"] h1')&.text).to eq(english)
        expect(page.at_css('section[lang="vi"] h1')&.text).to eq(vietnamese)
      end

      it "links to the home page in each language", :aggregate_failures do
        expect(page.css('section[lang="en"] a[href="/en"]').size).to eq(1)
        expect(page.css('section[lang="vi"] a[href="/vi"]').size).to eq(1)
      end

      it "loads nothing from outside the page, so it works when the app is down" do
        expect(page.css("link[href], script[src], img[src]")).to be_empty
      end
    end
  end
end
