import React from 'react';
import clsx from 'clsx';
import Link from '@docusaurus/Link';
import useBaseUrl from '@docusaurus/useBaseUrl';
import styles from './styles.module.css';

// Custom footer, matching the structure of the Blockchain Snapshots on AWS
// landing page (https://awslabs.github.io/blockchain-snapshots/): a brand
// column with the AWS logo and a disclaimer paragraph, two link columns
// (Project, Web3 on AWS), and a legal line. It sits on a Black surface with the
// two-color white primary logo (the library file, unchanged).
export default function Footer() {
  const logo = useBaseUrl('img/AWS_Logo_Primary_RGB_2c_White.svg');
  const year = new Date().getFullYear();
  return (
    <footer className={clsx('aws-surface-black', styles.footer)}>
      <div className="aws-container">
        <div className={styles.grid}>
          <div className={styles.brand}>
            <img className={styles.logo} src={logo} alt="AWS" />
            <p className={styles.note}>
              Provided &ldquo;AS IS&rdquo; without warranty. This is an{' '}
              <code>aws-samples</code> project, not an AWS service, and
              carries no SLA.
            </p>
          </div>
          <nav aria-label="Project">
            <h2 className={styles.heading}>Project</h2>
            <ul>
              <li>
                <a href="https://github.com/aws-samples/aws-blockchain-node-runners">
                  GitHub repository
                </a>
              </li>
              <li>
                <Link to="/docs/getting-started/quickstart">Getting started</Link>
              </li>
              <li>
                <a href="https://github.com/aws-samples/aws-blockchain-node-runners/blob/main/LICENSE">
                  License (MIT-0)
                </a>
              </li>
              <li>
                <a href="https://github.com/aws-samples/aws-blockchain-node-runners/security/policy">
                  Security
                </a>
              </li>
              <li>
                <a href="https://github.com/aws-samples/aws-blockchain-node-runners/blob/main/CONTRIBUTING.md">
                  Contributing
                </a>
              </li>
            </ul>
          </nav>
          <nav aria-label="Web3 on AWS">
            <h2 className={styles.heading}>Web3 on AWS</h2>
            <ul>
              <li>
                <a href="https://aws.amazon.com/web3/">Web3 on AWS</a>
              </li>
              <li>
                <a href="https://aws.amazon.com/blogs/web3/">AWS Web3 Blog</a>
              </li>
              <li>
                <a href="https://awslabs.github.io/blockchain-snapshots/">
                  Blockchain Snapshots on AWS
                </a>
              </li>
              <li>
                <a href="https://registry.opendata.aws/aws-public-blockchain/">
                  AWS Public Blockchain Data
                </a>
              </li>
              <li>
                <a href="https://startups.aws.com/lp/web3">
                  AWS Activate for Web3 Startups
                </a>
              </li>
            </ul>
          </nav>
        </div>
        <p className={styles.legal}>
          © {year}, Amazon Web Services, Inc. or its affiliates. All rights
          reserved.
        </p>
      </div>
    </footer>
  );
}
