# frozen_string_literal: true

class CreateRecordingStudioMessagesPublicContactIpAttempts < ActiveRecord::Migration[8.1]
  def change
    create_table :recording_studio_messages_public_contact_ip_attempts, id: :uuid do |t|
      t.string :ip_digest, null: false, limit: 64
      t.datetime :created_at, null: false

      t.index %i[ip_digest created_at],
              name: "index_public_contact_ip_attempts_on_digest_and_time"
    end
  end
end
