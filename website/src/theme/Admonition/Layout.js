import React from 'react';
import Layout from '@theme-original/Admonition/Layout';

// The stock theme ships default admonition titles as lowercase words ("info",
// "tip") and uppercases them with CSS. The AWS brand sets sentence case
// everywhere, so a default title gets a capital first letter instead (see
// .aws-default-title in src/css/custom.css). A title written in the markdown
// (":::info My title") is a string and renders as authored.
export default function LayoutWrapper(props) {
  const {title} = props;
  const isDefaultTitle = Boolean(title) && typeof title !== 'string';
  return (
    <Layout
      {...props}
      title={
        isDefaultTitle ? <span className="aws-default-title">{title}</span> : title
      }
    />
  );
}
