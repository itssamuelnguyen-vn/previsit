require "rails_helper"

# M10: every password field has a show/hide button (shared/_password_field.html.slim). The markup, without a browser;
# the behavior (JavaScript, focus, caret) is in spec/system/show_password_spec.rb.
RSpec.describe "Password fields", type: :request do
  let(:user) { create(:user) }

  # [page, the field ids, the autocomplete each must keep]
  def pages
    {
      "sign in" => [ new_session_path, { "password" => "current-password" } ],
      "sign up" => [ new_registration_path, { "user_password" => "new-password", "user_password_confirmation" => "new-password" } ],
      "new password" => [ edit_password_path(user.password_reset_token),
                          { "password" => "new-password", "password_confirmation" => "new-password" } ]
    }
  end

  def html = Nokogiri::HTML(response.body)

  it "gives every password field on sign in, sign up and new password its own button", :aggregate_failures do
    pages.each do |name, (path, fields)|
      get path
      expect(html.css('input[type="password"]').map { it["id"] }).to match_array(fields.keys), name

      fields.each do |id, autocomplete|
        input = html.at_css("input##{id}")
        button = html.at_css("button[aria-controls='#{id}']")

        expect(input["autocomplete"]).to eq(autocomplete), "#{name}: #{id} keeps its autocomplete"
        expect(input["class"]).to include("pr-12"), "#{name}: #{id} keeps its text clear of the button"
        expect(button["type"]).to eq("button"), "#{name}: the button never sends the form"
        label = id.end_with?("_confirmation") ? "Show password confirmation" : "Show password"
        expect(button["aria-label"]).to eq(label), "#{name}: #{id} has its own name"
        expect(button["aria-pressed"]).to eq("false")
        expect(button).to have_attribute("hidden"), "#{name}: no dead button without JavaScript"
      end
    end
  end

  it "turns off spell check and auto-capitalization, which would see the password once shown", :aggregate_failures do
    get new_session_path
    input = html.at_css("input#password")

    expect(input["spellcheck"]).to eq("false")
    expect(input["autocapitalize"]).to eq("off")
    expect(input["autocorrect"]).to eq("off")
  end

  it "labels the button in Vietnamese under /vi" do
    get new_session_path(locale: :vi)

    expect(html.at_css("button[aria-controls='password']")["aria-label"]).to eq("Hiện mật khẩu")
  end

  # Two buttons named the same on one page cannot be told apart by a screen reader (advisor's check of #73).
  it "never gives two buttons on one page the same name, in English and Vietnamese", :aggregate_failures do
    [ :en, :vi ].each do |locale|
      [ new_registration_path(locale:), edit_password_path(user.password_reset_token, locale:) ].each do |path|
        get path
        names = html.css("button[aria-controls]").map { it["aria-label"] }
        expect(names.size).to eq(2), path
        expect(names.uniq.size).to eq(2), "#{path}: #{names.inspect}"
      end
    end

    get new_registration_path(locale: :vi)
    expect(html.at_css("button[aria-controls='user_password_confirmation']")["aria-label"]).to eq("Hiện mật khẩu nhập lại")
  end

  it "keeps the sign-up error linked to its field" do
    post registration_path, params: { user: { email_address: "a@example.com", password: "short", password_confirmation: "short" } }

    expect(html.at_css("input#user_password")["aria-describedby"]).to be_present
  end
end
