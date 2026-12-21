# frozen_string_literal: true

module Dummy
  class PickerModalController < ApplicationController
    def show
      @root = picker_root
    end

    def twice
    end

    def with_picker
    end

    def picker_then_modal
    end

    def with_nav
    end

    def nav_then_modal
    end

    private

    def picker_root
      return if params[:root_id].blank?

      RecordingStudio::Recording.find_by(id: params[:root_id])
    end
  end
end
