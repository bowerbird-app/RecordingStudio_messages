# frozen_string_literal: true

class AddClientTokenToRecordingStudioMessages < ActiveRecord::Migration[8.1]
  def change
    add_column :recording_studio_messages, :client_token, :string
    add_index :recording_studio_messages, :client_token, unique: true
  end
end
