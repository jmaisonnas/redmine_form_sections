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
    unclassified = IssueCustomField.create!(name: 'Editor unclassified field', field_format: 'string', trackers: [tracker])
    yaml = { 'trackers' => { tracker.id => [{ 'title' => 'Editor test section', 'columns' => 1, 'rows' => [[field.id]] }] } }.to_yaml

    with_settings(plugin_redmine_form_sections: { 'layouts_yaml' => yaml }) do
      %w[fr en].each do |locale|
        admin.update_column(:language, locale)
        get EDITOR_PATH, params: { tracker_id: tracker.id }

        assert_response :success
        assert_select "#admin-menu a[href='#{EDITOR_PATH}']", text: 'Form Sections', count: 1
        assert_select ".rfs-editor-edit-controls form[method='get'][action='#{EDITOR_PATH}'] select#tracker_id", count: 1
        assert_select '.rfs-editor-edit-controls #rfs-editor-save-controls[hidden]' do
          assert_select 'input.rfs-editor-save-button[form="rfs-editor-titles-form"][value=?]',
                        I18n.t(:button_rfs_editor_save, locale: locale), count: 1
        end
        assert_select 'label[for="tracker_id"]',
                      text: I18n.t(:label_rfs_editor_tracker_configuration, locale: locale)
        help_label = I18n.t(:label_rfs_editor_columns_help, locale: locale)
        assert_select '#rfs-editor-section-list fieldset[data-rfs-section] > legend', text: 'Editor test section', count: 1
        assert_select '#rfs-editor-section-list select[data-rfs-columns]', count: 1 do
          assert_select 'option', count: 4
          assert_select 'option[selected][value="1"]', text: I18n.t(:label_rfs_editor_column_count, locale: locale, count: 1)
          assert_select 'option[value="4"]', text: I18n.t(:label_rfs_editor_column_count, locale: locale, count: 4)
        end
        assert_select '#rfs-editor-section-list > [data-rfs-section-item] > button[data-rfs-action="add-section"][aria-label=?]:not([title])',
                      I18n.t(:label_rfs_editor_add_before_section, locale: locale, number: 1), count: 1 do
          if RedmineFormSectionsEditorController.helpers.respond_to?(:sprite_icon)
            assert_select 'svg.icon-svg[aria-hidden="true"] use[href$="#icon--add"]', count: 1
          else
            assert_select 'span.icon-only.icon-add', count: 1
          end
        end
        assert_select '#rfs-editor-section-list > button[data-rfs-action="add-section"][aria-label=?]:not([title])',
                      I18n.t(:label_rfs_editor_add_after_last_section, locale: locale), count: 1
        assert_select '#rfs-editor-section-list button.rfs-editor-section-handle[draggable="true"][aria-label=?]:not([title])',
                      I18n.t(:label_rfs_editor_move_section, locale: locale), count: 1
        assert_select '#rfs-editor-section-list .rfs-editor-section-heading .rfs-editor-section-columns details[data-rfs-columns-help][hidden]', count: 1 do
          assert_select 'summary[aria-label=?]:not([title]) > .rfs-editor-action-icon[aria-hidden="true"]', help_label, count: 1 do
            if RedmineFormSectionsEditorController.helpers.respond_to?(:sprite_icon)
              assert_select 'svg.icon-svg[aria-hidden="true"] use[href$="#icon--help"]', count: 1
            else
              assert_select '.rfs-editor-legacy-icon.icon-help', count: 1
            end
          end
          assert_select 'summary + span.rfs-editor-columns-help-text',
                        text: I18n.t(:text_rfs_editor_columns_occupied, locale: locale), count: 1
        end
        assert_select 'form#rfs-editor-titles-form[action=?]', rfs_editor_save_path(tracker_id: tracker.id) do
          assert_select 'input[name="_method"][value="patch"]', count: 1
          assert_select '[data-rfs-column="left"] .rfs-editor-field[data-field-id=?][draggable="true"]', field.id.to_s, count: 1 do
            assert_select 'button[data-rfs-action="place-field"][aria-label=?]:not([title]) > svg[aria-hidden="true"]',
                          I18n.t(:label_rfs_editor_move_named_field, name: field.name, locale: locale), count: 1
          end
          assert_select '#rfs-editor-section-list .rfs-editor-row > .rfs-editor-row-actions' do
            assert_select 'button[data-rfs-action="row-up"][disabled][aria-label=?]:not([title])',
                          I18n.t(:label_rfs_editor_row_up, locale: locale), count: 1
            assert_select 'button[data-rfs-action="row-down"][disabled][aria-label=?]:not([title])',
                          I18n.t(:label_rfs_editor_row_down, locale: locale), count: 1
            assert_select 'button[data-rfs-action="delete-row"][aria-label=?]:not([title])',
                          I18n.t(:label_rfs_editor_delete_row, locale: locale), count: 1
          end
          assert_select '#rfs-editor-section-list button[data-rfs-action="delete-section"][aria-label=?]:not([title])',
                        I18n.t(:label_rfs_editor_delete_section, locale: locale), count: 1
          assert_select 'button[data-rfs-action="add-row"]', count: 0
          assert_select '#rfs-editor-section-list .rfs-editor-append-row[hidden]', count: 1
          assert_select '#rfs-editor-section-list [data-rfs-wide][role="group"][aria-label=?]',
                        I18n.t(:label_rfs_editor_full_width, locale: locale), count: 1
          assert_select 'template#rfs-editor-section-template .rfs-editor-append-empty:not([hidden])', count: 1 do
            assert_select '[data-rfs-append="0"] [data-rfs-append-label="pair"] .rfs-editor-append-empty-label',
                          text: I18n.t(:label_rfs_editor_left, locale: locale), count: 1
            assert_select '[data-rfs-append="1"]:not([hidden]) .rfs-editor-append-empty-label',
                          text: I18n.t(:label_rfs_editor_right, locale: locale), count: 1
          end
          assert_select '#rfs-editor-row-template [data-rfs-cell]', count: 4
        end
        assert_select '[data-rfs-pool="true"].rfs-editor-pool-dropzone > .rfs-editor-unclassified > .rfs-editor-pool-search input#rfs-editor-field-search', count: 1
        assert_select '[data-rfs-pool="true"] > .rfs-editor-unclassified > .rfs-editor-pool-list > .rfs-editor-field[data-field-id=?]',
                      unclassified.id.to_s, count: 1
        assert_select '.rfs-editor-edit-controls #rfs-editor-status[role="status"]', count: 1
        assert_select '#rfs-editor-field-moved.rfs-editor-visually-hidden[role="status"]', count: 1
        assert_includes response.body, "editor.addEventListener('dragstart'"
        assert_includes response.body, "editor.addEventListener('drop'"

        get '/settings/plugin/redmine_form_sections'
        assert_response :success
        assert_select "a[href='#{EDITOR_PATH}']", text: I18n.t(:label_rfs_open_visual_editor, locale: locale), count: 1
      end
    end
  end

  def test_editor_shows_one_add_button_only_when_an_empty_tracker_is_selected
    log_user('admin', 'admin')
    with_settings(plugin_redmine_form_sections: { 'layouts_yaml' => "trackers: {}\n" }) do
      get EDITOR_PATH
      assert_response :success
      assert_select '.rfs-editor-edit-controls select#tracker_id', count: 1
      assert_select '#rfs-editor-save-controls, button[data-rfs-action="add-section"]', count: 0

      get EDITOR_PATH, params: { tracker_id: Tracker.first!.id }
      assert_response :success
      assert_select '#rfs-editor-section-list.rfs-editor-section-list-empty > button[data-rfs-action="add-section"][aria-label=?]:not([title])',
                    I18n.t(:label_rfs_editor_add_section), count: 1 do
        assert_select '.rfs-editor-add-section-label', text: I18n.t(:label_rfs_editor_add_section)
      end
      assert_select '#rfs-editor-section-list [data-rfs-section]', count: 0
    end
  end

  def test_editor_blocks_a_mixed_tracker_but_keeps_other_trackers_editable
    log_user('admin', 'admin')
    tracker, other_tracker = Tracker.first(2)
    mixed = [{ 'title' => 'Historical', 'left' => [999_998], 'right' => [999_999] },
             { 'title' => 'Rows', 'columns' => 1, 'rows' => [[7]] }]
    rows = [{ 'title' => 'Another tracker', 'columns' => 1, 'rows' => [[999_997]] }]
    original_yaml = { 'trackers' => { tracker.id => mixed, other_tracker.id => rows } }.to_yaml
    tracker_path = rfs_editor_path(tracker_id: tracker.id)

    with_settings(plugin_redmine_form_sections: { 'layouts_yaml' => original_yaml }) do
      get tracker_path
      assert_response :success
      assert_select '#rfs-editor-titles-form', count: 0
      assert_select '[role="alert"] a[href=?]:not([data-method]):not([data-turbo-method])', rfs_migration_path,
                    text: I18n.t(:label_rfs_migrate_layouts), count: 1
      assert_select 'a[href=?]', plugin_settings_path('redmine_form_sections'),
                    text: I18n.t(:label_rfs_open_yaml_editor), count: 1

      get rfs_migration_path
      assert_response :success
      assert_select 'form[method="post"][action=?]', rfs_migrate_path, count: 1
      assert_equal original_yaml, Setting.plugin_redmine_form_sections.fetch('layouts_yaml')

      patch EDITOR_PATH, params: update_params(tracker, original_yaml)
      assert_redirected_to tracker_path
      assert_equal I18n.t(:text_rfs_editor_migration_required), flash[:error]
      assert_equal original_yaml, Setting.plugin_redmine_form_sections.fetch('layouts_yaml')

      get rfs_editor_path(tracker_id: other_tracker.id)
      assert_response :success
      assert_select '#rfs-editor-titles-form', count: 1
      assert_select '#rfs-editor-save-controls[hidden]', count: 1
      assert_select 'a[href=?]', rfs_migration_path, count: 0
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

  def test_editor_saves_full_width_normalization_without_overwriting_a_legacy_tracker
    log_user('admin', 'admin')
    tracker, other_tracker = Tracker.first(2)
    wide = IssueCustomField.create!(name: 'Wide editor field', field_format: 'text',
                                   trackers: [tracker], full_width_layout: '1')
    ordinary = IssueCustomField.create!(name: 'Other editor field', field_format: 'string', trackers: [tracker])
    unknown = 9_007_199_254_740_993
    rows = { 'title' => 'Other section', 'columns' => 2, 'rows' => [[ordinary.id, nil]] }
    explicit = { 'title' => 'Explicit rows', 'columns' => 4,
                 'rows' => [[nil, wide.id, nil, unknown], [nil, nil, nil, nil]] }
    dedicated = explicit.merge('rows' => [[nil, nil, nil, unknown], [wide.id, nil, nil, nil], [nil, nil, nil, nil]])
    other = [{ 'title' => 'Another tracker', 'left' => [ordinary.id] }]
    original_yaml = { 'trackers' => { tracker.id => [rows, explicit], other_tracker.id => other } }.to_yaml

    with_settings(plugin_redmine_form_sections: { 'layouts_yaml' => original_yaml }) do
      get EDITOR_PATH, params: { tracker_id: tracker.id }
      assert_response :success
      assert_equal original_yaml, Setting.plugin_redmine_form_sections.fetch('layouts_yaml')
      assert_select '#rfs-editor-section-list [data-rfs-section]', count: 2
      assert_select '#rfs-editor-section-list [data-rfs-wide] [data-field-id=?]', wide.id.to_s
      assert_select '#rfs-editor-section-list [data-rfs-wide-row][hidden] [data-rfs-column="left"][data-rfs-wide-id=?]', wide.id.to_s
      assert_select '#rfs-editor-section-list [data-rfs-column-count="4"]' do
        assert_select 'select[data-rfs-columns] option[selected][value="4"]', count: 1
        assert_select '[data-rfs-append]:not([hidden])', count: 4
        assert_select '[data-rfs-append="3"] [data-rfs-append-label="numbered"]', count: 1
        assert_select '[data-rfs-column="4"] .rfs-editor-field-warning[data-field-id=?]', unknown.to_s
      end
      assert_select '[data-rfs-save-notice]', count: 1
      assert_select 'p[data-rfs-save-notice][data-rfs-normalization-notice]',
                    text: I18n.t(:text_rfs_editor_dedicated_full_width_rows), count: 1
      assert_select '#rfs-editor-save-controls:not([hidden]) .rfs-editor-unsaved[hidden]', count: 1
      assert_select '#rfs-editor-section-list .rfs-editor-field-warning[data-field-id=?]', unknown.to_s
      assert_select '#rfs-editor-sections-json', count: 1 do |inputs|
        assert_equal [rows, dedicated], JSON.parse(inputs.first['value'])
      end

      edited = [{ title: 'Explicit rows', columns: 4,
                  rows: [[nil, nil, nil, unknown.to_s], [wide.id.to_s, nil, nil, nil], [nil, nil, nil, nil]] },
                { title: 'Other section', columns: 3, rows: [[nil, nil, ordinary.id.to_s]] }]
      patch EDITOR_PATH, params: update_params(tracker, original_yaml).merge(sections_json: edited.to_json)
      assert_redirected_to rfs_editor_path(tracker_id: tracker.id)
      saved = YAML.safe_load(Setting.plugin_redmine_form_sections.fetch('layouts_yaml')).fetch('trackers')
      assert_equal [
        dedicated.merge('rows' => [[nil, nil, nil, unknown], [wide.id, nil, nil, nil]]),
        { 'title' => 'Other section', 'columns' => 3, 'rows' => [[nil, nil, ordinary.id]] }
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
