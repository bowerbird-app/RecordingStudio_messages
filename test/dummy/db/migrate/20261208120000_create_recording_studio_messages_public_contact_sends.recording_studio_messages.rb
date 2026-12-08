# frozen_string_literal: true

class CreateRecordingStudioMessagesPublicContactSends < ActiveRecord::Migration[8.1]
  def change
    create_table :recording_studio_messages_public_contact_sends, id: :uuid do |t|
      t.uuid :mount_recording_id, null: false
      t.uuid :public_contact_intent_id
      t.datetime :created_at, null: false

      t.index %i[mount_recording_id created_at],
              name: "index_public_contact_sends_on_mount_and_time"
      t.index :public_contact_intent_id,
              unique: true,
              where: "public_contact_intent_id IS NOT NULL",
              name: "index_public_contact_sends_on_intent"
    end
  end
end
