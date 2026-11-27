require 'digest'

module RedmineFormSections
  module SettingsControllerPatch

    def self.included(base)
      base.before_action :rfs_validate_plugin_settings, only: :plugin
    end

    private

    def rfs_validate_plugin_settings
      # Ne concerne que l'enregistrement des paramètres de notre plugin.
      return unless request.post? &&
                    params[:id].to_s == 'redmine_form_sections'

      settings = params[:settings]&.permit!.to_h || {}
      @rfs_saved_yaml = Setting.plugin_redmine_form_sections['layouts_yaml']
      @rfs_yaml_fingerprint = params[:yaml_fingerprint].to_s

      if @rfs_yaml_fingerprint != Digest::SHA256.hexdigest(@rfs_saved_yaml.to_s)
        return rfs_render_settings_error(settings, l(:error_rfs_editor_configuration_changed), :conflict)
      end

      # Déclenche une exception si le YAML est incorrect.
      RedmineFormSections::LayoutProvider.parse_config!(
        settings['layouts_yaml']
      )

    rescue RedmineFormSections::LayoutProvider::InvalidConfiguration => e
      rfs_render_settings_error(settings, l(e.translation_key, **e.interpolation), :unprocessable_entity)
    end

    def rfs_render_settings_error(settings, message, status)
      # Reconstituer les variables attendues par la vue native Redmine.
      @plugin = Redmine::Plugin.find(:redmine_form_sections)
      @partial = @plugin.settings[:partial]
      @settings = settings

      # Afficher l'erreur et conserver le YAML saisi.
      flash.now[:error] = message

      # Interrompre l'enregistrement.
      render 'settings/plugin', status: status
    end
  end
end
