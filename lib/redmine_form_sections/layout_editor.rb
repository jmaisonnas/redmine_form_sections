# Copyright (C) 2026 Julien Maisonnas

require 'yaml'

module RedmineFormSections
  class LayoutEditor

    def self.dedicate_full_width_rows(sections, full_width_ids)
      sections.map do |section|
        rows = section.fetch('rows').flat_map do |row|
          wide_ids = row.select { |id| full_width_ids.include?(id) }
          next [row] if wide_ids.empty?

          ordinary = row.map { |id| full_width_ids.include?(id) ? nil : id }
          wide_rows = wide_ids.map { |id| Array.new(section.fetch('columns')).tap { |cells| cells[0] = id } }
          ordinary.any? ? [ordinary] + wide_rows : wide_rows
        end
        section.merge('rows' => rows)
      end
    end

    def self.build_yaml(yaml_text:, tracker_id:, sections:)

      # Lire et valider la configuration existante.
      config = RedmineFormSections::LayoutProvider.parse_config!(
        yaml_text
      )

      # Vérifier l'identifiant du tracker.
      id = Integer(tracker_id)

      unless id.positive?
        raise ArgumentError
      end

      if LayoutProvider.legacy_sections(config['trackers'].fetch(id, [])).any?
        raise LayoutProvider::InvalidConfiguration.new(:text_rfs_editor_migration_required)
      end

      unless sections.is_a?(Array) && sections.all? { |section| section.is_a?(Hash) && section.key?('rows') }
        raise LayoutProvider::InvalidConfiguration.new(:error_rfs_editor_invalid_layout)
      end

      # Modifier uniquement la configuration du tracker concerné.
      if sections == []

        # Sans disposition personnalisée, le tracker doit
        # conserver le formulaire natif de Redmine.
        config['trackers'].delete(id)

      else

        # Le navigateur transmet les IDs comme texte décimal pour les conserver sans perte.
        config['trackers'][id] = sections.map do |section|
          rows = section['rows']
          next section unless rows.is_a?(Array)

          section.merge('rows' => rows.map do |row|
            next row unless row.is_a?(Array)

            row.map do |field_id|
              field_id.is_a?(String) && field_id.match?(/\A[1-9][0-9]*\z/) ? field_id.to_i : field_id
            end
          end)
        end

      end

      # Valider avant de retirer les lignes entièrement vides.
      config = RedmineFormSections::LayoutProvider.parse_config!(
        YAML.dump(config)
      )

      config['trackers'].fetch(id, []).each do |section|
        section['rows'].reject! { |row| row.all?(&:nil?) }
      end
      YAML.dump(config)

    rescue ArgumentError, TypeError

      raise RedmineFormSections::LayoutProvider::InvalidConfiguration.new(
        :error_rfs_yaml_invalid_tracker,
        tracker_id: tracker_id.inspect
      )

    end

  end
end
