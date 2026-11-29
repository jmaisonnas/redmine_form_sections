require File.expand_path('../../../../test/test_helper', __dir__)
require 'digest'

class RedmineFormSectionsLayoutMigrationTest < Redmine::IntegrationTest
  SETTINGS_PATH = '/settings/plugin/redmine_form_sections'.freeze
  LEGACY_YAML = "trackers:\n  1:\n    - title: Historical\n      left: [1]\n".freeze

  def test_global_migration_only_changes_historical_sections
    log_user('admin', 'admin')
    tracker, rows_tracker = Tracker.first(2)
    wide = IssueCustomField.create!(name: 'Wide migration field', field_format: 'text',
                                    trackers: [tracker], full_width_layout: '1')
    ordinary = IssueCustomField.create!(name: 'Paired migration field', field_format: 'string', trackers: [tracker])
    unknown_field = 9_007_199_254_740_993
    unknown_tracker = 999_999
    explicit = { 'title' => 'Keep these rows', 'columns' => 2, 'rows' => [[123, nil], [nil, nil]] }
    rows_only = { 'title' => 'Unchanged layout', 'columns' => 1, 'rows' => [[456]] }
    mixed = [{ 'title' => 'Pair and wide field', 'left' => [wide.id, ordinary.id], 'right' => [unknown_field] }, explicit]
    legacy = [{ 'title' => 'Empty right column', 'left' => [unknown_field], 'right' => [] },
              { 'title' => 'One column', 'left' => [123] }]
    original = "# Original comment\n" + { 'trackers' => {
      tracker.id => mixed, rows_tracker.id => [rows_only], unknown_tracker => legacy
    } }.to_yaml.sub(/\A---\n/, '')

    with_settings(plugin_redmine_form_sections: { 'layouts_yaml' => original, 'other_setting' => 'keep me' }) do
      get SETTINGS_PATH
      assert_response :success
      assert_select 'a[href=?]', rfs_migration_path, count: 1

      get rfs_migration_path
      assert_response :success
      assert_select 'p', text: I18n.t(:text_rfs_migration_confirmation, count: 2)
      assert_select 'ul.rfs-migration-trackers' do
        assert_select 'li', count: 2
        assert_select 'li', text: I18n.t(:text_rfs_migration_tracker, name: tracker.name, id: tracker.id), count: 1
        assert_select 'li', text: I18n.t(:text_rfs_migration_unknown_tracker, id: unknown_tracker), count: 1
        assert_select 'li', text: I18n.t(:text_rfs_migration_tracker, name: rows_tracker.name, id: rows_tracker.id), count: 0
      end
      assert_select 'p', text: I18n.t(:text_rfs_migration_yaml_warning)
      assert_select 'a[href=?]', rfs_export_path, count: 1
      assert_select 'form[method="post"][action=?]', rfs_migrate_path do
        assert_select 'a[href=?]', SETTINGS_PATH, text: I18n.t(:button_cancel), count: 1
        assert_select 'input[name="yaml_fingerprint"][value=?]', Digest::SHA256.hexdigest(original), count: 1
      end

      get rfs_export_path
      assert_equal original, response.body

      get SETTINGS_PATH
      assert_equal original, saved_yaml

      post rfs_migrate_path, params: { yaml_fingerprint: Digest::SHA256.hexdigest(original) }
      assert_redirected_to SETTINGS_PATH
      saved = YAML.safe_load(saved_yaml).fetch('trackers')
      assert_equal [tracker.id, rows_tracker.id, unknown_tracker], saved.keys
      assert_equal [{ 'title' => 'Pair and wide field', 'columns' => 2,
                      'rows' => [[ordinary.id, unknown_field], [wide.id, nil]] }, explicit], saved.fetch(tracker.id)
      assert_equal [rows_only], saved.fetch(rows_tracker.id)
      assert_equal [{ 'title' => 'Empty right column', 'columns' => 2, 'rows' => [[unknown_field, nil]] },
                    { 'title' => 'One column', 'columns' => 1, 'rows' => [[123]] }], saved.fetch(unknown_tracker)
      assert_equal 'keep me', Setting.plugin_redmine_form_sections.fetch('other_setting')

      current = saved_yaml
      post rfs_migrate_path, params: { yaml_fingerprint: Digest::SHA256.hexdigest(original) }
      assert_redirected_to SETTINGS_PATH
      assert_equal I18n.t(:notice_rfs_no_migration_needed), flash[:notice]
      assert_equal current, saved_yaml

      get SETTINGS_PATH
      assert_select 'a[href=?]', rfs_migration_path, count: 0
    end
  end

  def test_no_migration_action_on_a_fresh_installation
    log_user('admin', 'admin')
    original = "trackers: {}\n"
    with_settings(plugin_redmine_form_sections: { 'layouts_yaml' => original }) do
      get SETTINGS_PATH
      assert_select 'a[href=?]', rfs_migration_path, count: 0

      get rfs_migration_path
      assert_redirected_to SETTINGS_PATH
      assert_equal original, saved_yaml
    end
  end

  def test_stale_confirmation_and_invalid_yaml_do_not_write
    log_user('admin', 'admin')
    current = "trackers:\n  1:\n    - title: Keep me\n      left: [1]\n"
    with_settings(plugin_redmine_form_sections: { 'layouts_yaml' => current }) do
      post rfs_migrate_path, params: { yaml_fingerprint: Digest::SHA256.hexdigest("trackers: {}\n") }
      assert_redirected_to SETTINGS_PATH
      assert_equal I18n.t(:error_rfs_editor_configuration_changed), flash[:error]
      assert_equal current, saved_yaml
    end

    invalid_yaml = 'trackers: ['
    with_settings(plugin_redmine_form_sections: { 'layouts_yaml' => invalid_yaml }) do
      get SETTINGS_PATH
      assert_select 'a[href=?]', rfs_migration_path, count: 0
      post rfs_migrate_path, params: { yaml_fingerprint: Digest::SHA256.hexdigest(invalid_yaml) }
      assert_redirected_to SETTINGS_PATH
      assert flash[:error].present?
      assert_equal invalid_yaml, saved_yaml
    end
  end

  def test_migration_requires_an_administrator
    log_user('jsmith', 'jsmith')
    with_settings(plugin_redmine_form_sections: { 'layouts_yaml' => LEGACY_YAML }) do
      get rfs_migration_path
      assert_response :forbidden
      post rfs_migrate_path, params: { yaml_fingerprint: Digest::SHA256.hexdigest(LEGACY_YAML) }
      assert_response :forbidden
      assert_equal LEGACY_YAML, saved_yaml
    end
  end

  def test_migration_preserves_the_confirmation_through_sudo
    Redmine::SudoMode.stubs(:enabled?).returns(true)
    log_user('admin', 'admin')
    fingerprint = Digest::SHA256.hexdigest(LEGACY_YAML)

    with_settings(plugin_redmine_form_sections: { 'layouts_yaml' => LEGACY_YAML }) do
      travel(Redmine::SudoMode.timeout + 1.minute) do
        post rfs_migrate_path, params: { yaml_fingerprint: fingerprint }
        assert_response :success
        assert_select 'form#sudo-form input[name="sudo_password"]', count: 1
        assert_select 'form#sudo-form input[name="yaml_fingerprint"][value=?]', fingerprint, count: 1
        assert_equal LEGACY_YAML, saved_yaml

        post rfs_migrate_path, params: { yaml_fingerprint: fingerprint, sudo_password: 'admin' }
        assert_redirected_to SETTINGS_PATH
        assert_equal [[1]], YAML.safe_load(saved_yaml).fetch('trackers').fetch(1).first.fetch('rows')
      end
    end
  end

  private

  def saved_yaml
    Setting.plugin_redmine_form_sections.fetch('layouts_yaml')
  end
end
