import React from 'react';
import CookieConsent, { Cookies, getCookieConsentValue } from "react-cookie-consent";
import {useLocation} from '@docusaurus/router';

// Default implementation, that you can customize
export default function Root({children}) {
    let location = useLocation();

    React.useEffect(() => {
        // check if dataLayer exists i.e can we track or not?
        if (typeof dataLayer !== 'undefined') {
            // send new event to Google Tag Manager
            dataLayer.push({event: 'pageview'});
        }
    }, [location]);

  return <>
        {/* Cookie consent tracking. disableStyles turns off the library's inline
            styles (including its translucent overlay); the .aws-cookie classes in
            src/css/custom.css style the banner in the AWS brand. */}
        <CookieConsent
            buttonText="I understand"
            enableDeclineButton
            declineButtonText="No thanks"
            disableStyles
            containerClasses="aws-cookie"
            contentClasses="aws-cookie__text"
            buttonWrapperClasses="aws-cookie__actions"
            buttonClasses="aws-cookie__button"
            declineButtonClasses="aws-cookie__button aws-cookie__button--secondary"
            overlayClasses="aws-cookie-overlay"
            location="top"
            overlay="true"
            setDeclineCookie>
         We use cookies to ensure you get the best experience on our website.
         </CookieConsent>
        {children}
    </>;
}
