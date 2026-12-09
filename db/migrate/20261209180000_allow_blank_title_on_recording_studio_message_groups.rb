# frozen_string_literal: true

class AllowBlankTitleOnRecordingStudioMessageGroups < ActiveRecord::Migration[8.1]
  def change
    change_column_null :recording_studio_message_groups, :title, true
  end
end
