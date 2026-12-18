import React from 'react';
import clsx from 'clsx';
import GLYPHS from './glyphs';
import PRESETS from './presets';
import styles from './styles.module.css';

// AWS blocks for the landing page (brand layout: Iterate, uniform blocks), like the strips on the
// Blockchain Snapshots on AWS site. They are purely graphic. Glyph outlines are the library's,
// unchanged; the square takes an accent color and the glyph is always black.
const SIZE = 150; // one block, in glyph units

// A composition of blocks. `align` places it when the page is narrower or wider than the composition.
export function BlockStrip({preset, align = 'center', className}) {
  const {cols, rows, blocks} = PRESETS[preset];
  return (
    <div
      className={clsx(styles.strip, styles[align], className)}
      style={{'--cols': cols, '--rows': rows}}
      aria-hidden="true">
      <svg
        className={styles.svg}
        viewBox={`0 0 ${cols * SIZE} ${rows * SIZE}`}
        focusable="false">
        {blocks.map(([col, row, glyph, color]) => (
          <g
            key={`${col}-${row}`}
            transform={`translate(${col * SIZE} ${row * SIZE})`}>
            <rect
              width={SIZE}
              height={SIZE}
              style={{fill: color}}
              shapeRendering="crispEdges"
            />
            {GLYPHS[glyph].map((d, i) => (
              <path key={i} d={d} style={{fill: 'var(--aws-black)'}} />
            ))}
          </g>
        ))}
      </svg>
    </div>
  );
}

// A section head that shares its row with a composition at the edge of the page, so the text uses the
// space beside the blocks. `side` is the edge the blocks sit on: 'end' (right) puts the text at the
// start of the content column, 'start' (left) puts the text after the blocks. Under 960 px wide the
// blocks sit above the text.
export function BlockMasthead({preset, side = 'end', children}) {
  const {cols, rows} = PRESETS[preset];
  return (
    <div
      className={clsx(styles.masthead, side === 'start' ? styles.mastheadStart : styles.mastheadEnd)}
      style={{'--cols': cols, '--rows': rows}}>
      <BlockStrip
        preset={preset}
        align={side === 'start' ? 'start' : 'end'}
        className={styles.mastheadStrip}
      />
      <div className={clsx(side === 'end' && 'aws-container', styles.mastheadText)}>
        {children}
      </div>
    </div>
  );
}

export default BlockStrip;
