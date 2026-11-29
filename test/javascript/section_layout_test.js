'use strict';

function testSectionLayout(planSections) {
  const otherFieldsTitle = 'Autres champs';
  const cases = [
    {
      name: 'explicit empty cells keep two columns and the left field order',
      sections: [{ title: '<b>Title</b>', columns: 2, rows: [[2, null], [1, null]] }],
      fields: [{ id: '1' }, { id: 2 }],
      expected: [['<b>Title</b>', 2, [[2, null], [1, null]], []]]
    },
    {
      name: 'full-width fields follow the left-then-right configured order',
      sections: [
        { title: 'Mixed', columns: 2, rows: [[1, 2], [3, null], [4, null]] },
        { title: 'Wide only', columns: 1, rows: [[5]] }
      ],
      fields: [
        { id: '1' }, { id: '2' }, { id: '4', fullWidth: true },
        { id: '3', fullWidth: true }, { id: '5', fullWidth: true }
      ],
      expected: [['Mixed', 2, [[1, 2]], [3, 4]], ['Wide only', 1, [], [5]]]
    },
    {
      name: 'unclassified fields keep the native column distribution and an odd count favors the left column',
      sections: [{ title: 'Configured', columns: 1, rows: [[1]] }],
      fields: [
        { id: '1' }, { id: '5' }, { id: '6', fullWidth: true }, { id: '3' },
        { id: '4' }, { id: '7', fullWidth: true }
      ],
      expected: [['Configured', 1, [[1]], []], [otherFieldsTitle, 2, [[5, 4], [3, null]], [6, 7]]]
    },
    {
      name: 'sections with absent fields are skipped and a populated right column is kept',
      sections: [{ title: 'Missing', columns: 1, rows: [[9]] }, { title: 'Right', columns: 2, rows: [[8, 1]] }],
      fields: [{ id: '1' }],
      expected: [['Right', 2, [[null, 1]], []]]
    },
    {
      name: 'other fields can contain only full-width fields',
      sections: [{ title: 'Configured', columns: 1, rows: [[1]] }],
      fields: [{ id: '1' }, { id: '2', fullWidth: true }],
      expected: [['Configured', 1, [[1]], []], [otherFieldsTitle, 2, [], [2]]]
    },
    {
      name: 'all available fields go to other fields when configured fields are absent',
      sections: [{ title: 'Missing', columns: 1, rows: [[9]] }],
      fields: [{ id: '1' }],
      expected: [[otherFieldsTitle, 2, [[1, null]], []]]
    },
    {
      name: 'no configured sections means no layout even when fields exist',
      sections: [],
      fields: [{ id: '1' }],
      expected: []
    },
    {
      name: 'an explicit position is retained when its neighbor is full-width or absent',
      sections: [{ title: 'Configured', columns: 2, rows: [[9, 1], [2, 3], [8, null], [4, 5]] }],
      fields: [{ id: 1 }, { id: 2, fullWidth: true }, { id: 3 }, { id: 4 }, { id: 5 }],
      expected: [['Configured', 2, [[null, 1], [null, 3], [4, 5]], [2]]]
    },
    {
      name: 'native width changes work with the existing dedicated and mixed rows',
      sections: [{ title: 'Transitions', columns: 2, rows: [[1, 2], [3, null], [4, 5]] }],
      fields: [{ id: 1 }, { id: 2, fullWidth: true }, { id: 3 }, { id: 4 }, { id: 5, fullWidth: true }],
      expected: [['Transitions', 2, [[1, null], [3, null], [4, null]], [2, 5]]]
    },
    {
      name: 'a formerly wide field keeps its right cell in an unnormalized row',
      sections: [{ title: 'Mixed', columns: 2, rows: [[1, 2], [3, null]] }],
      fields: [{ id: 1 }, { id: 2 }, { id: 3, fullWidth: true }],
      expected: [['Mixed', 2, [[1, 2]], [3]]]
    },
    {
      name: 'no available fields means no empty section is created',
      sections: [{ title: 'Missing', columns: 1, rows: [[1]] }],
      fields: [],
      expected: []
    }
  ];

  const ids = fields => fields.map(field => field ? Number(field.id) : null);
  for (const { name, sections, fields, expected } of cases) {
    const actual = planSections(sections, fields, otherFieldsTitle).map(section => [
      section.title, section.columns, section.rows.map(ids), ids(section.fullWidth)
    ]);
    if (JSON.stringify(actual) !== JSON.stringify(expected)) {
      throw new Error(`${name}\nExpected: ${JSON.stringify(expected)}\nActual: ${JSON.stringify(actual)}`);
    }
  }
  return cases.length;
}

// Run with: node test/javascript/section_layout_test.js
if (typeof module !== 'undefined' && require.main === module) {
  const { readFileSync } = require('node:fs');
  const { resolve } = require('node:path');
  const filename = resolve(__dirname, '../../app/views/redmine_form_sections/_section_layout.js.erb');
  const source = readFileSync(filename, 'utf8');
  const planSections = new Function(`${source}\nreturn planSections;`)();
  console.log(`${testSectionLayout(planSections)} section layout tests passed`);
}
