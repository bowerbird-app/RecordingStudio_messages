# frozen_string_literal: true

require "test_helper"

class PublicContactSendMigrationTest < ActiveSupport::TestCase
  TABLE = :recording_studio_messages_public_contact_sends

  def test_down_drops_the_table_and_up_restores_it
    migration = migration_instance
    connection = ActiveRecord::Base.connection

    assert connection.table_exists?(TABLE)
    migration.migrate(:down)
    assert_not connection.table_exists?(TABLE)

    migration.migrate(:up)
    assert connection.table_exists?(TABLE)
    indexes = connection.indexes(TABLE)
    intent = indexes.find { |index| index.name == "index_public_contact_sends_on_intent" }
    mount = indexes.find { |index| index.name == "index_public_contact_sends_on_mount_and_time" }
    assert intent.unique
    assert_equal ["public_contact_intent_id"], intent.columns
    assert_equal %w[mount_recording_id created_at], mount.columns
  ensure
    restore_table(migration)
  end

  private

  def migration_instance
    unless defined?(CreateRecordingStudioMessagesPublicContactSends)
      load Rails.root.join("../../db/migrate/20261208120000_create_recording_studio_messages_public_contact_sends.rb")
    end
    CreateRecordingStudioMessagesPublicContactSends.new
  end

  def restore_table(migration)
    return if migration.nil?
    return if ActiveRecord::Base.connection.table_exists?(TABLE)

    migration.migrate(:up)
  end
end
