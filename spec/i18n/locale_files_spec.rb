require "rails_helper"

# BR-070: every UI text exists in English and Vietnamese.
# Compares our own files only (config/locales/en.yml and vi.yml), not the rails-i18n gem.
# Plural keys (one / other) are kept in both files, even though Vietnamese only uses "other".
RSpec.describe "Locale files" do
  def keys_in(locale)
    flatten_keys(YAML.load_file(Rails.root.join("config/locales/#{locale}.yml")).fetch(locale.to_s))
  end

  def flatten_keys(hash, prefix = nil)
    hash.flat_map do |key, value|
      full_key = [ prefix, key ].compact.join(".")
      value.is_a?(Hash) ? flatten_keys(value, full_key) : [ full_key ]
    end
  end

  describe "BR-070: en.yml and vi.yml have the same keys" do
    it "has no key that exists in only one of the files", :aggregate_failures do
      en_keys = keys_in(:en)
      vi_keys = keys_in(:vi)

      expect(en_keys - vi_keys).to be_empty, "missing in vi.yml: #{(en_keys - vi_keys).join(', ')}"
      expect(vi_keys - en_keys).to be_empty, "missing in en.yml: #{(vi_keys - en_keys).join(', ')}"
    end
  end
end
