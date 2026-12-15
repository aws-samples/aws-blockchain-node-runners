// @ts-check
// Note: type annotations allow type checking and IDEs autocompletion

// Code blocks follow the AWS brand: palette colors only and no colored text.
// White on Black, with comments in Warm Gray (#7E7A72, 4.91:1 on Black). Both
// color modes use the same theme, so code blocks stay Black on White pages and
// get a hairline border on Black pages (see src/css/custom.css).
const awsCodeTheme = {
  plain: {color: '#FFFFFF', backgroundColor: '#000000'},
  styles: [
    {
      types: ['comment', 'prolog', 'doctype', 'cdata'],
      style: {color: '#7E7A72'},
    },
  ],
};

/** @type {import('@docusaurus/types').Config} */
const config = {
  title: 'AWS Blockchain Node Runners',
  tagline: 'AI-driven blockchain node infrastructure experimentation on AWS',
  favicon: 'img/favicon.ico',

  // Set the production url of your site here
  url: 'https://aws-samples.github.io',
  // Set the /<baseUrl>/ pathname under which your site is served
  // For GitHub pages deployment, it is often '/<projectName>/'
  baseUrl: '/aws-blockchain-node-runners/',
  trailingSlash: false,
  onBrokenLinks: 'warn',
  onBrokenMarkdownLinks: 'warn',

  // GitHub pages deployment config.
  // If you aren't using GitHub pages, you don't need these.
  organizationName: 'aws-samples', // Usually your GitHub org/user name.
  projectName: 'aws-blockchain-node-runners', // Usually your repo name.
  githubHost: 'github.com',

  markdown: {
    format: 'detect',
  },

  // Even if you don't use internalization, you can use this field to set useful
  // metadata like html lang. For example, if your site is Chinese, you may want
  // to replace "en" with "zh-Hans".
  i18n: {
    defaultLocale: 'en',
    locales: ['en'],
  },

  presets: [
    [
      'classic',
      /** @type {import('@docusaurus/preset-classic').Options} */
      ({
        docs: {
          sidebarPath: require.resolve('./sidebars.js'),
          editUrl:
            'https://github.com/aws-samples/aws-blockchain-node-runners/website',
        },
        theme: {
          customCss: require.resolve('./src/css/custom.css'),
        },
      }),
    ],
  ],

  plugins: [
    [
      '@docusaurus/plugin-google-gtag',
      {
        trackingID: 'G-KEK2TQ67TP',
        anonymizeIP: true,
      },
    ],
    [
      '@docusaurus/plugin-google-tag-manager',
      {
        containerId: 'GTM-WQ97QTTR',
      },
    ],
  ],

  themeConfig:
    /** @type {import('@docusaurus/preset-classic').ThemeConfig} */
    ({
      // Replace with your project's social card
      image: 'img/docusaurus-social-card.jpg',
      navbar: {
        // The navbar is Black in both color modes, like the Blockchain Snapshots
        // on AWS site, so it always carries the White two-color primary logo,
        // the library original, unchanged.
        style: 'dark',
        logo: {
          alt: 'AWS',
          src: 'img/AWS_Logo_Primary_RGB_2c_White.svg',
          width: 71,
          height: 44,
        },
        title: 'Blockchain Node Runners on AWS',
        items: [
          {
            type: 'doc',
            docId: 'getting-started/quickstart',
            position: 'right',
            label: 'Getting started',
          },
          {
            type: 'doc',
            docId: 'blueprints/about',
            position: 'right',
            label: 'Blueprints',
          },
          {
            type: 'doc',
            docId: 'guides/configuration-reference',
            position: 'right',
            label: 'Guides',
          },
          {
            type: 'doc',
            docId: 'ai-prompts/deploy-with-ai',
            position: 'right',
            label: 'AI prompts',
          },
          {
            href: 'https://github.com/aws-samples/aws-blockchain-node-runners',
            label: 'GitHub',
            position: 'right',
          },
        ],
      },
      footer: {
        style: 'dark',
      },
      prism: {
        theme: awsCodeTheme,
        darkTheme: awsCodeTheme,
        additionalLanguages: ['bash', 'diff', 'json'],
      },
      // White surfaces are the brand default; Black is the dark mode.
      colorMode: {
        defaultMode: 'light',
        disableSwitch: false,
        respectPrefersColorScheme: true,
      },
      themeConfig: {
        // Declare some <meta> tags
        metadata: [
          {name: 'keywords', content: 'blockchain, aws, cloud'},
        ],
      },
    }),
};

module.exports = config;
