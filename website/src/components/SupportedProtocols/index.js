import React from 'react';
import clsx from 'clsx';
import Link from '@docusaurus/Link';
import {BlockMasthead} from '@site/src/components/BrandBlocks';
import styles from './styles.module.css';

const Protocols = [
  {name: 'Ethereum', detail: 'Execution + consensus clients'},
  {name: 'Solana', detail: 'Agave & Frankendancer'},
  {name: 'Base', detail: 'OP Stack Layer 2'},
  {name: 'BNB Chain', detail: 'BNB Smart Chain'},
  {name: 'Bitcoin', detail: 'Bitcoin Core nodes'},
];

export default function SupportedProtocols() {
  return (
    <section
      className={clsx('aws-surface-white', 'aws-section', 'aws-section--strip')}
      aria-labelledby="blueprints-heading">
      <BlockMasthead preset="stairs" side="start">
        <div className="aws-section-head">
          <p className="aws-tag">Blueprints</p>
          <h2 className="aws-section-title" id="blueprints-heading">
            Six built-in blueprints, any protocol you add
          </h2>
          <p className="aws-section-lead">
            Ships with five production protocols plus a Dummy reference
            blueprint for testing. Add your own without touching the CDK
            core — or install one a community member already published.
          </p>
        </div>
      </BlockMasthead>
      <div className="aws-container">
        <div className={styles.grid}>
          {Protocols.map((protocol) => (
            <div key={protocol.name} className={styles.card}>
              <h3 className={styles.cardName}>{protocol.name}</h3>
              <p className={styles.cardDetail}>{protocol.detail}</p>
            </div>
          ))}
          <Link
            to="/docs/blueprints/about"
            className={clsx(styles.card, styles.cardAction)}>
            <span className={styles.cardName}>+ Your protocol</span>
            <span className={styles.cardDetail}>
              Add a blueprint, no core changes
            </span>
          </Link>
        </div>
        <Link className="aws-link aws-link--arrow" to="/docs/blueprints/about">
          Explore all blueprints
        </Link>
      </div>
    </section>
  );
}
