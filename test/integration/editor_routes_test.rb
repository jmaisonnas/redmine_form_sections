require File.expand_path('../../../../test/test_helper', __dir__)
require 'digest'

class RedmineFormSectionsEditorRoutesTest < Redmine::IntegrationTest
  EDITOR_PATH = '/redmine_form_sections/editor'.freeze

  def test_legacy_editor_routes_and_helpers_are_removed
    routes = Rails.application.routes
    %i[get patch].each do |method|
      assert_raises(ActionController::RoutingError) do
        routes.recognize_path('/redmine_form_sections_pro', method: method)
      end
    end
    assert_not_respond_to routes.url_helpers, :rfs_pro_path
    assert_not_respond_to routes.url_helpers, :rfs_pro_save_path
  end

  def test_editor_routes_require_an_administrator
    log_user('jsmith', 'jsmith')
    original_yaml = Setting.plugin_redmine_form_sections.fetch('layouts_yaml')

    get EDITOR_PATH
    assert_response :forbidden
    patch EDITOR_PATH, params: update_params(Tracker.first!, original_yaml)
    assert_response :forbidden
    assert_equal original_yaml, Setting.plugin_redmine_form_sections.fetch('layouts_yaml')
  end

  def test_editor_menu_forms_and_drag_and_drop_markup_in_both_locales
    log_user('admin', 'admin')
    admin = User.find_by!(login: 'admin')
    tracker = Tracker.first!
    field = IssueCustomField.create!(name: 'Editor route field', field_format: 'string', trackers: [tracker])
    yaml = { 'trackers' => { tracker.id => [{ 'title' => 'Editor test section', 'left' => [field.id] }] } }.to_yaml

    with_settings(plugin_redmine_form_sections: { 'layouts_yaml' => yaml }) do
      %w[fr en].each do |locale|
        admin.update_column(:language, locale)
        get EDITOR_PATH, params: { tracker_id: tracker.id }

        assert_response :success
        assert_select "#admin-menu a[href='#{EDITOR_PATH}']", text: 'Form Sections', count: 1
        assert_select "form[action='#{EDITOR_PATH}'] select#tracker_id", count: 1
        assert_select 'label[for="tracker_id"]',
                      text: I18n.t(:label_rfs_editor_tracker_configuration, locale: locale)
        assert_select '#rfs-editor-section-list details[data-rfs-columns-help][hidden] > summary',
                      text: I18n.t(:label_rfs_editor_columns_help, locale: locale), count: 1
        assert_select 'form#rfs-editor-titles-form[action=?]', rfs_editor_save_path(tracker_id: tracker.id) do
          assert_select 'input[name="_method"][value="patch"]', count: 1
          assert_select 'input.rfs-editor-save-button[value=?]', I18n.t(:button_rfs_editor_save, locale: locale)
          assert_select '[data-rfs-column="left"] .rfs-editor-field[data-field-id=?]', field.id.to_s, count: 1
        end
        assert_select '[data-rfs-pool="true"]', count: 1
        assert_includes response.body, "editor.addEventListener('dragstart'"
        assert_includes response.body, "editor.addEventListener('drop'"

        get '/settings/plugin/redmine_form_sections'
        assert_response :success
        assert_select "a[href='#{EDITOR_PATH}']", text: I18n.t(:label_rfs_open_visual_editor, locale: locale), count: 1
      end
    end
  end

  def test_legacy_tracker_offers_explicit_conversion_and_cancel_keeps_saved_layout
    log_user('admin', 'admin')
    tracker, other_tracker = Tracker.first(2)
    legacy = [{ 'title' => 'Historical', 'left' => [999_998], 'right' => [999_999] }]
    other = [{ 'title' => 'Another tracker', 'left' => [999_997] }]
    original_yaml = { 'trackers' => { tracker.id => legacy, other_tracker.id => other } }.to_yaml
    tracker_path = rfs_editor_path(tracker_id: tracker.id)
    proposed = nil

    with_settings(plugin_redmine_form_sections: { 'layouts_yaml' => original_yaml }) do
      # Opening and the GET behind Annuler both keep the recorded layout intact.
      2.times do
        get tracker_path
        assert_response :success
        assert_select '#rfs-editor-save-controls:not([hidden])', count: 1 do
          assert_select 'input.rfs-editor-save-button', count: 1
          assert_select 'button#rfs-editor-cancel[type="button"][data-cancel-url=?]', tracker_path, count: 1
          assert_select '.rfs-editor-unsaved[hidden]', count: 1
        end
        assert_select '[data-rfs-save-notice]', text: I18n.t(:text_rfs_editor_save_as_rows), count: 1
        assert_select '#rfs-editor-sections-json', count: 1 do |inputs|
          proposed = JSON.parse(inputs.first['value'])
        end
        assert_equal original_yaml, Setting.plugin_redmine_form_sections.fetch('layouts_yaml')
      end

      patch EDITOR_PATH, params: update_params(tracker, original_yaml).merge(sections_json: proposed.to_json)
      assert_redirected_to tracker_path
      saved = YAML.safe_load(Setting.plugin_redmine_form_sections.fetch('layouts_yaml')).fetch('trackers')
      assert_equal [{ 'title' => 'Historical', 'columns' => 2, 'rows' => [[999_998, 999_999]] }], saved.fetch(tracker.id)
      assert_equal other, saved.fetch(other_tracker.id)

      get tracker_path
      assert_response :success
      assert_select '#rfs-editor-save-controls[hidden]', count: 1
      assert_select '[data-rfs-save-notice]', count: 0
    end
  end

  def test_editor_update_preserves_reauthentication
    Redmine::SudoMode.stubs(:enabled?).returns(true)
    log_user('admin', 'admin')
    tracker = Tracker.first!
    original_yaml = "trackers: {}\n"

    with_settings(plugin_redmine_form_sections: { 'layouts_yaml' => original_yaml }) do
      travel(Redmine::SudoMode.timeout + 1.minute) do
        params = update_params(tracker, original_yaml)
        patch EDITOR_PATH, params: params

        assert_response :success
        assert_select 'form#sudo-form input[name="sudo_password"]', count: 1
        assert_equal original_yaml, Setting.plugin_redmine_form_sections.fetch('layouts_yaml')

        patch EDITOR_PATH, params: params.merge(sudo_password: 'admin')

        assert_redirected_to rfs_editor_path(tracker_id: tracker.id)
        saved = RedmineFormSections::LayoutProvider.parse_config!(Setting.plugin_redmine_form_sections.fetch('layouts_yaml'))
        assert_equal JSON.parse(params[:sections_json]), saved.fetch('trackers').fetch(tracker.id)
      end
    end
  end

  def test_editor_opens_and_saves_a_mixed_tracker_without_overwriting_other_trackers
    log_user('admin', 'admin')
    tracker, other_tracker = Tracker.first(2)
    wide = IssueCustomField.create!(name: 'Wide editor field', field_format: 'text',
                                   trackers: [tracker], full_width_layout: '1')
    ordinary = IssueCustomField.create!(name: 'Other editor field', field_format: 'string', trackers: [tracker])
    unknown = 9_007_199_254_740_993
    legacy = { 'title' => 'Historical', 'left' => [ordinary.id], 'right' => [] }
    explicit = { 'title' => 'Explicit rows', 'columns' => 2,
                 'rows' => [[unknown, wide.id], [nil, nil]] }
    dedicated = explicit.merge('rows' => [[unknown, nil], [wide.id, nil], [nil, nil]])
    other = [{ 'title' => 'Another tracker', 'left' => [ordinary.id] }]
    original_yaml = { 'trackers' => { tracker.id => [legacy, explicit], other_tracker.id => other } }.to_yaml

    with_settings(plugin_redmine_form_sections: { 'layouts_yaml' => original_yaml }) do
      get EDITOR_PATH, params: { tracker_id: tracker.id }
      assert_response :success
      assert_equal original_yaml, Setting.plugin_redmine_form_sections.fetch('layouts_yaml')
      assert_select '#rfs-editor-section-list [data-rfs-section]', count: 2
      assert_select '#rfs-editor-section-list [data-rfs-wide] [data-field-id=?]', wide.id.to_s
      assert_select '#rfs-editor-section-list [data-rfs-wide-row][hidden] [data-rfs-column="left"][data-rfs-wide-id=?]', wide.id.to_s
      assert_select '[data-rfs-save-notice]', count: 1
      assert_select 'p[data-rfs-save-notice][data-rfs-normalization-notice]',
                    text: I18n.t(:text_rfs_editor_save_as_rows_with_full_width), count: 1
      assert_select '#rfs-editor-save-controls:not([hidden]) .rfs-editor-unsaved[hidden]', count: 1
      assert_select '#rfs-editor-section-list .rfs-editor-field-warning[data-field-id=?]', unknown.to_s
      assert_select '#rfs-editor-sections-json', count: 1 do |inputs|
        assert_equal [
          { 'title' => 'Historical', 'columns' => 2, 'rows' => [[ordinary.id, nil]] },
          dedicated
        ], JSON.parse(inputs.first['value'])
      end

      edited = [{ title: 'Explicit rows', columns: 2, rows: [[unknown.to_s, nil], [wide.id.to_s, nil], [nil, nil]] },
                { title: 'Historical', columns: 2, rows: [[nil, ordinary.id.to_s]] }]
      patch EDITOR_PATH, params: update_params(tracker, original_yaml).merge(sections_json: edited.to_json)
      assert_redirected_to rfs_editor_path(tracker_id: tracker.id)
      saved = YAML.safe_load(Setting.plugin_redmine_form_sections.fetch('layouts_yaml')).fetch('trackers')
      assert_equal [
        dedicated.merge('rows' => [[unknown, nil], [wide.id, nil]]),
        { 'title' => 'Historical', 'columns' => 2, 'rows' => [[nil, ordinary.id]] }
      ], saved.fetch(tracker.id)
      assert_equal other, saved.fetch(other_tracker.id)

      get EDITOR_PATH, params: { tracker_id: tracker.id }
      assert_response :success
      assert_select '[data-rfs-normalization-notice]', count: 0
    end
  end

  def test_editor_reflects_both_native_width_changes_without_saving
    log_user('admin', 'admin')
    tracker = Tracker.first!
    pair, changing, dedicated = [false, false, true].each_with_index.map do |wide, index|
      IssueCustomField.create!(name: "Width transition #{index}", field_format: 'text',
                               trackers: [tracker], full_width_layout: wide ? '1' : '0')
    end
    unknown = 999_999
    layout = [{ 'title' => 'Transitions', 'columns' => 2,
                'rows' => [[pair.id, changing.id], [dedicated.id, nil], [nil, unknown]] }]
    original_yaml = { 'trackers' => { tracker.id => layout } }.to_yaml

    with_settings(plugin_redmine_form_sections: { 'layouts_yaml' => original_yaml }) do
      get EDITOR_PATH, params: { tracker_id: tracker.id }
      assert_response :success
      assert_select '[data-rfs-normalization-notice]', count: 0
      assert_select '[data-rfs-column="right"] [data-field-id=?]', changing.id.to_s
      assert_select '[data-rfs-wide] [data-field-id=?]', dedicated.id.to_s

      changing.update!(full_width_layout: '1')
      dedicated.update!(full_width_layout: '0')
      get EDITOR_PATH, params: { tracker_id: tracker.id }
      assert_response :success
      assert_select '[data-rfs-save-notice][data-rfs-normalization-notice]',
                    text: I18n.t(:text_rfs_editor_dedicated_full_width_rows), count: 1
      assert_select '#rfs-editor-save-controls:not([hidden]) .rfs-editor-unsaved[hidden]', count: 1
      assert_select '[data-rfs-wide] [data-field-id=?]', changing.id.to_s
      assert_select '[data-rfs-wide] [data-field-id=?]', dedicated.id.to_s, count: 0
      assert_select '[data-rfs-column="left"] [data-field-id=?]', dedicated.id.to_s
      assert_select '#rfs-editor-sections-json', count: 1 do |inputs|
        assert_equal [
          layout.first.merge('rows' => [[pair.id, nil], [changing.id, nil], [dedicated.id, nil], [nil, unknown]])
        ], JSON.parse(inputs.first['value'])
      end
      assert_equal original_yaml, Setting.plugin_redmine_form_sections.fetch('layouts_yaml')

      changing.update!(full_width_layout: '0')
      get EDITOR_PATH, params: { tracker_id: tracker.id }
      assert_response :success
      assert_select '[data-rfs-normalization-notice]', count: 0
      assert_select '[data-rfs-column="right"] [data-field-id=?]', changing.id.to_s
      assert_select '#rfs-editor-sections-json', count: 1 do |inputs|
        assert_equal layout, JSON.parse(inputs.first['value'])
      end
      assert_equal original_yaml, Setting.plugin_redmine_form_sections.fetch('layouts_yaml')
    end
  end

  private

  def update_params(tracker, yaml)
    {
      tracker_id: tracker.id,
      yaml_fingerprint: Digest::SHA256.hexdigest(yaml),
      sections_json: [{ title: 'Updated', columns: 1, rows: [[1]] }].to_json
    }
  end
end
