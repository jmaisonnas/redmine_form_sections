require 'minitest/autorun'
require_relative '../../lib/redmine_form_sections/layout_provider'

class LayoutProviderTest < Minitest::Test

  def test_empty_configuration_is_valid
    assert_equal({ 'trackers' => {} }, RedmineFormSections::LayoutProvider.parse_config!("trackers: {}\n"))
  end

  def test_invalid_yaml_returns_nil
    invalid_yaml = "trackers:\n  1: ["
  
    config = RedmineFormSections::LayoutProvider.parse_config(invalid_yaml)
  
    assert_nil config
  end

  def test_invalid_structure_returns_nil
    invalid_yaml = <<~YAML
      trackers:
        1:
          - title: "Client"
            left: "incorrect"
            right: [3]
    YAML

    config = RedmineFormSections::LayoutProvider.parse_config(invalid_yaml)

    assert_nil config
  end

  def test_duplicate_field_in_same_tracker_is_rejected
    yaml = <<~YAML
      trackers:
        1:
          - title: Application
            left: [1, 2]
            right: [3]

          - title: Client
            left: [4]
            right: [1]
    YAML

    error = assert_raises(
      RedmineFormSections::LayoutProvider::InvalidConfiguration
    ) do
      RedmineFormSections::LayoutProvider.parse_config!(yaml)
    end

    assert_equal :error_rfs_yaml_duplicate_field, error.translation_key
    assert_equal 1, error.interpolation[:tracker_id]
    assert_equal 1, error.interpolation[:field_id]
  end

  def test_same_field_can_be_used_by_different_trackers
    yaml = <<~YAML
      trackers:
        1:
          - title: Application
            left: [1]

        2:
          - title: Assistance
            left: [1]
    YAML

    config = RedmineFormSections::LayoutProvider.parse_config!(yaml)

    assert_equal [1], config['trackers'][1][0]['left']
    assert_equal [1], config['trackers'][2][0]['left']
  end

  def test_rejects_unknown_section_property
    yaml = <<~YAML
      trackers:
        1:
          - title: "Application"
            left: [1]
            rigth: [2]
    YAML

    error = assert_raises(
      RedmineFormSections::LayoutProvider::InvalidConfiguration
    ) do
      RedmineFormSections::LayoutProvider.parse_config!(yaml)
    end

    assert_equal(
      :error_rfs_yaml_unknown_section_key,
      error.translation_key
    )

    assert_equal 'rigth', error.interpolation[:key]
  end

  def test_explicit_rows_and_legacy_sections_can_coexist
    sections = [
      { 'title' => 'Single', 'columns' => 1, 'rows' => [[11]] },
      { 'title' => 'Explicit', 'columns' => 2, 'rows' => [[12, 31], [15, nil], [nil, 44]] },
      { 'title' => 'Three', 'columns' => 3, 'rows' => [[nil, 51, 52]] },
      { 'title' => 'Four', 'columns' => 4, 'rows' => [[61, nil, nil, 64]] },
      { 'title' => 'Legacy', 'left' => [16], 'right' => [] }
    ]
    config = { 'trackers' => { 1 => sections } }

    assert_equal config, RedmineFormSections::LayoutProvider.parse_config!(config.to_yaml)
  end

  def test_rejects_invalid_explicit_rows
    [
      { 'columns' => 5, 'rows' => [[1, 2, 3, 4, 5]] },
      { 'columns' => '4', 'rows' => [[1, 2, 3, 4]] },
      { 'columns' => 4, 'rows' => [[1, nil, 3]] },
      { 'columns' => 3, 'rows' => [[1, nil, 3, 4]] },
      { 'columns' => 2, 'rows' => [[1], [nil, 2]] },
      { 'columns' => 1, 'rows' => [['1']] },
      { 'columns' => 2, 'rows' => [[nil, nil]] },
      { 'columns' => 2, 'rows' => [[1, 2]], 'left' => [3] },
      { 'columns' => 2, 'rows' => [[1, 2]], 'full_width' => [3] }
    ].each do |attributes|
      config = { 'trackers' => { 1 => [{ 'title' => 'Explicit' }.merge(attributes)] } }

      assert_nil RedmineFormSections::LayoutProvider.parse_config(config.to_yaml), attributes.inspect
    end
  end

  def test_duplicate_fields_are_rejected_across_layout_formats
    config = { 'trackers' => { 1 => [
      { 'title' => 'Explicit', 'columns' => 2, 'rows' => [[nil, 15]] },
      { 'title' => 'Legacy', 'left' => [15] }
    ] } }

    error = assert_raises(RedmineFormSections::LayoutProvider::InvalidConfiguration) do
      RedmineFormSections::LayoutProvider.parse_config!(config.to_yaml)
    end
    assert_equal :error_rfs_yaml_duplicate_field, error.translation_key
    assert_equal 15, error.interpolation[:field_id]
  end

end
