// AWS block compositions for the landing page. Blocks are uniform squares, 1/24 of the page width
// (60 px at 1440 px). Each block is one square in one accent color with its glyph in black. Colors
// follow the brand's ratio (about 25% Smile Orange, 50% bright, 25% dark) and every composition
// starts or ends with Smile Orange. Entries are [col, row, glyph, color].
//
// valley   24 blocks (6 orange, 12 bright, 6 dark): a full-width strip that steps down and up.
// cluster   9 blocks (2, 5, 2): snapped blocks that sit at the right edge, beside a section head.
// stairs    6 blocks (2, 3, 1): a path that climbs from the left edge, beside a section head.
const O = 'var(--aws-smile-orange)';

const PRESETS = {
  valley: {
    cols: 24,
    rows: 3,
    blocks: [
      [0, 0, 'arc-1', O],
      [1, 0, 'node-3', 'var(--aws-bright-purple-2)'],
      [2, 0, 'chain-2', 'var(--aws-dark-blue-1)'],
      [3, 0, 'crescent-2', 'var(--aws-bright-yellow-2)'],
      [4, 1, 'node-1', 'var(--aws-dark-pink-2)'],
      [5, 1, 'chain-3', 'var(--aws-bright-blue-1)'],
      [6, 1, 'crescent-3', 'var(--aws-bright-green-2)'],
      [7, 2, 'arc-3', O],
      [8, 2, 'chain-1', 'var(--aws-bright-pink-2)'],
      [9, 2, 'node-2', 'var(--aws-dark-green-1)'],
      [10, 2, 'crescent-1', 'var(--aws-prime-blue)'],
      [11, 2, 'arc-2', 'var(--aws-bright-yellow-1)'],
      [12, 2, 'chain-2', O],
      [13, 1, 'node-3', 'var(--aws-dark-purple-2)'],
      [14, 1, 'crescent-2', 'var(--aws-bright-pink-1)'],
      [15, 1, 'arc-1', 'var(--aws-bright-green-1)'],
      [16, 0, 'chain-3', 'var(--aws-bright-purple-1)'],
      [17, 0, 'node-1', O],
      [18, 0, 'crescent-1', 'var(--aws-dark-orange-2)'],
      [19, 0, 'arc-3', 'var(--aws-bright-blue-1)'],
      [20, 0, 'chain-1', 'var(--aws-bright-pink-2)'],
      [21, 0, 'node-2', O],
      [22, 0, 'crescent-3', 'var(--aws-dark-green-2)'],
      [23, 0, 'arc-2', O],
    ],
  },
  cluster: {
    cols: 4,
    rows: 3,
    blocks: [
      [0, 0, 'node-1', 'var(--aws-prime-blue)'],
      [1, 0, 'crescent-2', 'var(--aws-dark-green-2)'],
      [2, 0, 'chain-3', 'var(--aws-bright-yellow-2)'],
      [3, 0, 'arc-3', O],
      [0, 1, 'crescent-1', O],
      [1, 1, 'chain-2', 'var(--aws-bright-pink-2)'],
      [2, 1, 'node-3', 'var(--aws-bright-purple-2)'],
      [3, 1, 'arc-2', 'var(--aws-dark-pink-2)'],
      [3, 2, 'chain-1', 'var(--aws-bright-green-1)'],
    ],
  },
  stairs: {
    cols: 4,
    rows: 3,
    blocks: [
      [0, 2, 'node-2', O],
      [1, 2, 'arc-1', 'var(--aws-bright-blue-1)'],
      [1, 1, 'chain-1', 'var(--aws-dark-purple-2)'],
      [2, 1, 'crescent-2', 'var(--aws-bright-pink-1)'],
      [2, 0, 'node-1', 'var(--aws-bright-yellow-1)'],
      [3, 0, 'arc-3', O],
    ],
  },
};

export default PRESETS;
