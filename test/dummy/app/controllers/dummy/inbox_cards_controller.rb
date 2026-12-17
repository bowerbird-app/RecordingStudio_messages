# frozen_string_literal: true

module Dummy
  class InboxCardsController < ApplicationController
    def show
      @actor = Current.actor || current_user
      @mount = DummyCatalog.inbox_mount_recording
    end

    def widget
      @actor = Current.actor || current_user
      @mount = DummyCatalog.inbox_mount_recording
    end

    def overview
      @actor = Current.actor || current_user
      @mount = DummyCatalog.inbox_mount_recording
    end

    def overview_empty
      @actor = empty_actor
      @mount = DummyCatalog.inbox_mount_recording
    end

    private

    def empty_actor
      user = User.find_or_create_by!(email: "overview-empty@example.com") do |record|
        record.password = "Password"
        record.password_confirmation = "Password"
        record.name = "Empty Overview"
      end
      return user unless user.class.column_names.include?("confirmed_at") && user.confirmed_at.nil?

      user.update_column(:confirmed_at, Time.current)
      user
    end
  end
end
