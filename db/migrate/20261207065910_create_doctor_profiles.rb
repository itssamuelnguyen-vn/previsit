class CreateDoctorProfiles < ActiveRecord::Migration[8.1]
  def change
    create_table :doctor_profiles do |t|
      t.references :user, null: false, foreign_key: true, index: { unique: true }
      t.string :display_name, null: false
      t.string :specialty, null: false
      t.text :bio

      t.timestamps
    end
  end
end
