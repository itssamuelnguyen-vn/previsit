# BR-065: the patient's display name (M12). Optional: NULL means "not set", and the header shows the part of the email
# before "@". The check keeps out what the model already refuses, so a write that skips validations cannot store an
# empty name or one over 40 characters. char_length counts characters, as Ruby's length does on the NFC string.
class AddDisplayNameToUsers < ActiveRecord::Migration[8.1]
  def change
    add_column :users, :display_name, :string
    add_check_constraint :users, "display_name IS NULL OR char_length(display_name) BETWEEN 1 AND 40",
                         name: "users_display_name_check"
  end
end
