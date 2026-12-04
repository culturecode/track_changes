require "test_helper"

class ControllerTest < ActiveSupport::TestCase
  class PostsController < ApplicationController
    attribute_changes_to :current_user

    def create
      Post.create!(title: "Draft")
      head :ok
    end

    private

    def current_user
      "Alice"
    end
  end

  test "attributes changes made in an action to the named method's value" do
    dispatch(PostsController, :create)

    assert_equal "Alice", TrackChanges::Diff.last.changes_by
  end

  class ImportsController < ApplicationController
    attribute_changes_to :current_user, mechanism: "edit interface"
    attribute_changes_to :current_user, mechanism: "bulk edit", note: :bulk_edit_note, only: :bulk_create
    record_change_details note: "Corrected", only: :correct
    record_change_details note: :correction_note, only: :correct_with_note

    def create
      Post.create!(title: "Draft")
      head :ok
    end

    alias_method :bulk_create, :create
    alias_method :correct, :create
    alias_method :correct_with_note, :create

    private

    def current_user
      "Alice"
    end

    def bulk_edit_note
      "Rows 1-10"
    end

    def correction_note
      "Typo fixed"
    end
  end

  test "records a literal mechanism given to attribute_changes_to" do
    dispatch(ImportsController, :create)

    assert_equal ["Alice", "edit interface", nil], TrackChanges::Diff.last.slice(:changes_by, :mechanism, :note).values
  end

  test "records the value of a method named by a Symbol, for the actions given in only:" do
    dispatch(ImportsController, :bulk_create)

    assert_equal ["Alice", "bulk edit", "Rows 1-10"], TrackChanges::Diff.last.slice(:changes_by, :mechanism, :note).values
  end

  test "records a note from record_change_details, keeping the enclosing mechanism and attribution" do
    dispatch(ImportsController, :correct)

    assert_equal ["Alice", "edit interface", "Corrected"], TrackChanges::Diff.last.slice(:changes_by, :mechanism, :note).values
  end

  test "records the value of a method named by a Symbol in record_change_details" do
    dispatch(ImportsController, :correct_with_note)

    assert_equal ["Alice", "edit interface", "Typo fixed"], TrackChanges::Diff.last.slice(:changes_by, :mechanism, :note).values
  end

  test "requires a mechanism or note in record_change_details" do
    assert_raises(ArgumentError) { Class.new(ApplicationController) { record_change_details only: :create } }
  end

  test "rejects an option that is neither a change detail nor an around_action option" do
    assert_raises(ArgumentError) { Class.new(ApplicationController) { attribute_changes_to :current_user, mechansim: "typo" } }
    assert_raises(ArgumentError) { Class.new(ApplicationController) { record_change_details mechanism: "bulk edit", noet: "typo" } }
  end

  class OverridingController < ApplicationController
    attribute_changes_to :current_user, mechanism: "edit interface"
    record_change_details mechanism: "bulk edit"

    def create
      Post.create!(title: "Draft")
      head :ok
    end

    private

    def current_user
      "Alice"
    end
  end

  test "records the mechanism from the macro declared later when two set one" do
    dispatch(OverridingController, :create)

    assert_equal ["Alice", "bulk edit"], TrackChanges::Diff.last.slice(:changes_by, :mechanism).values
  end

  class ConditionalController < ApplicationController
    attribute_changes_to :current_user, except: :anonymous_create
    record_change_details mechanism: "API", if: :api_request?

    def create
      Post.create!(title: "Draft")
      head :ok
    end

    alias_method :anonymous_create, :create

    private

    def current_user
      "Alice"
    end

    def api_request?
      request.headers["X-API"].present?
    end
  end

  test "passes except: and if: to around_action" do
    dispatch(ConditionalController, :create)
    dispatch(ConditionalController, :anonymous_create)
    dispatch(ConditionalController, :create, "HTTP_X_API" => "1")

    assert_equal [["Alice", nil], [nil, nil], ["Alice", "API"]], TrackChanges::Diff.reorder(:id).pluck(:changes_by, :mechanism)
  end

  private

  def dispatch(controller, action, env = {})
    status, = controller.action(action).call(Rack::MockRequest.env_for("/", method: "POST", **env))
    assert_equal 200, status
  end
end
