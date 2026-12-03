# frozen_string_literal: true

class AddPendingProfileAttributesToUsers < ActiveRecord::Migration[8.1]
  def up
    return if column_exists?(:users, :pending_profile_attributes)

    add_column :users, :pending_profile_attributes, :jsonb
  end

  def down
    return unless column_exists?(:users, :pending_profile_attributes)

    remove_column :users, :pending_profile_attributes
  end
end
