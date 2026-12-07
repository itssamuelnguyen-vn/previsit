class AddConfirmedAtToUsers < ActiveRecord::Migration[8.1]
  def up
    add_column :users, :confirmed_at, :datetime

    # Accounts created before email confirmation existed count as confirmed (ADR-0005).
    execute "UPDATE users SET confirmed_at = created_at WHERE confirmed_at IS NULL"
  end

  def down
    remove_column :users, :confirmed_at
  end
end
