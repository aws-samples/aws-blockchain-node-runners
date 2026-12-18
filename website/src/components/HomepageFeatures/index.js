import React from 'react';
import clsx from 'clsx';
import BlockStrip from '@site/src/components/BrandBlocks';
import styles from './styles.module.css';

const FeatureList = [
  {
    title: 'AI-guided deployment',
    description: (
      <>
        Use AI assistants to deploy, configure, and troubleshoot blockchain
        nodes with guided workflows.
      </>
    ),
  },
  {
    title: 'Rapid experimentation',
    description: (
      <>
        Spin up nodes for any supported protocol in minutes using pre-built
        blueprints and sample configurations.
      </>
    ),
  },
  {
    title: 'Universal architecture',
    description: (
      <>
        One CDK framework supporting multiple protocols through a pluggable
        blueprint system.
      </>
    ),
  },
];

function Feature({title, description}) {
  return (
    <li className={clsx('aws-rule-top', styles.feature)}>
      <h3 className={styles.featureTitle}>{title}</h3>
      <p className={styles.featureBody}>{description}</p>
    </li>
  );
}

export default function HomepageFeatures() {
  return (
    <section
      className={clsx('aws-surface-white', 'aws-section', 'aws-section--strip')}>
      <BlockStrip preset="valley" className="aws-strip" />
      <div className="aws-container">
        <ul className={styles.featureList}>
          {FeatureList.map((props, idx) => (
            <Feature key={idx} {...props} />
          ))}
        </ul>
      </div>
    </section>
  );
}
