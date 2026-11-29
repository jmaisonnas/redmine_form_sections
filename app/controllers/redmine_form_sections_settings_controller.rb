require 'digest'

class RedmineFormSectionsSettingsController < ApplicationController
  layout 'admin'

  before_action :require_admin
  require_sudo_mode :migrate
  before_action :load_migration, only: %i[migration migrate]

  rescue_from RedmineFormSections::LayoutProvider::InvalidConfiguration, with: :invalid_migration

  def export
    # Récupérer le YAML enregistré dans Redmine.
    yaml_text = Setting.plugin_redmine_form_sections['layouts_yaml']

    # Transmettre le contenu au navigateur sous forme de fichier.
    send_data(
      yaml_text.to_s,
      filename: "redmine-form-sections-#{Date.current}.yml",
      type: 'application/x-yaml; charset=utf-8',
      disposition: 'attachment'
    )
  end

  def migration
    @tracker_names = Tracker.where(id: @legacy_trackers.keys).pluck(:id, :name).to_h
  end

  def migrate
    unless params[:yaml_fingerprint].to_s == @yaml_fingerprint
      flash[:error] = l(:error_rfs_editor_configuration_changed)
      return redirect_to plugin_settings_path('redmine_form_sections')
    end

    provider = RedmineFormSections::LayoutProvider
    full_width_ids = provider.legacy_full_width_ids(@legacy_trackers.values.flatten(1))
    @legacy_trackers.each_key do |tracker_id|
      sections = @config['trackers'].fetch(tracker_id)
      @config['trackers'][tracker_id] = provider.normalize_sections(sections, full_width_ids)
    end

    yaml_text = YAML.dump(@config)
    provider.parse_config!(yaml_text)
    Setting.plugin_redmine_form_sections = @settings.merge('layouts_yaml' => yaml_text)

    flash[:notice] = l(:notice_rfs_migration_complete, count: @legacy_trackers.size)
    redirect_to plugin_settings_path('redmine_form_sections')
  end

  private

  def load_migration
    @settings = Setting.plugin_redmine_form_sections
    yaml_text = @settings['layouts_yaml']
    provider = RedmineFormSections::LayoutProvider
    @config = provider.parse_config!(yaml_text)
    @legacy_trackers = provider.legacy_trackers(@config)
    @yaml_fingerprint = Digest::SHA256.hexdigest(yaml_text)
    return unless @legacy_trackers.empty?

    flash[:notice] = l(:notice_rfs_no_migration_needed)
    redirect_to plugin_settings_path('redmine_form_sections')
  end

  def invalid_migration(error)
    flash[:error] = l(error.translation_key, **error.interpolation)
    redirect_to plugin_settings_path('redmine_form_sections')
  end
end
