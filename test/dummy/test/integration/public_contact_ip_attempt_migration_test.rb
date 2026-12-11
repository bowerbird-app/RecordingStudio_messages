# frozen_string_literal: true

require "test_helper"

class PublicContactIpAttemptMigrationTest < ActiveSupport::TestCase
  TABLE = :recording_studio_messages_public_contact_ip_attempts

  def test_down_drops_the_table_and_up_restores_it
    migration = migration_instance
    connection = ActiveRecord::Base.connection

    assert connection.table_exists?(TABLE)
    migration.migrate(:down)
    assert_not connection.table_exists?(TABLE)

    migration.migrate(:up)
    assert connection.table_exists?(TABLE)
    indexes = connection.indexes(TABLE)
    digest = indexes.find { |index| index.name == "index_public_contact_ip_attempts_on_digest_and_time" }
    assert_equal %w[ip_digest created_at], digest.columns
    column = connection.columns(TABLE).find { |item| item.name == "ip_digest" }
    assert_equal 64, column.limit
    assert_equal false, column.null
  ensure
    restore_table(migration)
  end

  private

  def migration_instance
    unless defined?(CreateRecordingStudioMessagesPublicContactIpAttempts)
      load Rails.root.join(
        "../../db/migrate/20261211120000_create_recording_studio_messages_public_contact_ip_attempts.rb"
      )
    end
    CreateRecordingStudioMessagesPublicContactIpAttempts.new
  end

  def restore_table(migration)
    return if migration.nil?
    return if ActiveRecord::Base.connection.table_exists?(TABLE)

    migration.migrate(:up)
  end
end
