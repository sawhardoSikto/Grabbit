# Send a link to Grabbit

Build and open the new app once. Close older builds. The toolbar opens a popup with Open Grabbit and Copy link for the active page. Right-click a link, image or video and select **Send to Grabbit** for that address. The app asks for review before inspecting a browser link. No background download interception or browser cookie access is requested.

## Ardia and the video button

For Ardia or Chrome, run **Setup-Extension.command** in the root folder first. Choose the Chromium folder it reveals under Application Support. It is the version 0.9.4 extension. Keep an existing working installation or remove the old unpacked entry and load this folder, then reload existing tabs. On supported YouTube, Facebook and Vimeo video pages the button fades to 15 percent opacity after two seconds. Hover to restore it. The button uses the Grabbit review scheme. If the browser does not open the app, choose Copy link and paste it in Add URL. The context menu native host installer targets Chrome, Edge, Brave and Firefox. Ardia can use the button or popup without that installer. Safari and Firefox carry the same button scripts in their own manifests. Actual installation and custom URL handling on the target Mac require verification.

## Chrome, Edge, Brave

1. Run **Install-Browsers.command** from the extracted project. This compiles the Swift native host for the current Mac and registers it for the current user in four browser profiles.
2. Open the browser's Extensions page, enable developer mode and choose **Load unpacked**. Select the complete **Chromium** directory prepared under Application Support. Leave it in place.
3. Verify the extension ID against the one printed by the installer. The bundled public manifest key sets a stable ID. The host permits that exact origin only. Reload the extension if the native host was installed after the browser launched.

## Firefox

Run the same host installer. In Firefox 140 or newer, open `about:debugging#/runtime/this-firefox`, choose **Load Temporary Add-on**, then select **Browsers/Firefox/manifest.json**. Repeat after restarting Firefox. Permanent installation requires a signed add-on. The native host allowlist contains only the bundled Firefox extension ID.

## Safari

Run **Build-Safari.command** with full Xcode installed. The script uses Apple's Safari extension packager or converter to create a separate macOS container project and install the supplied Swift handler. Select your development team for the app and extension targets, set macOS 14 or newer, run the container from Xcode, and enable GrabbitSender in Safari Settings → Extensions. The Safari handler uses the review URL scheme registered by Grabbit. It does not need the Chromium host installer. The generated Xcode project is kept under Build/SafariProject.

## Check and remove

Send a public HTTPS link you control. Check that the intended Grabbit version opens, then cancel before inspection or review the address and choose a destination. A toolbar exclamation mark indicates a rejected URL or missing host. Browsers may restrict internal, private or protected pages. Blob URLs are local to the page and cannot be forwarded. Safari and system URL routing require verification on a Mac. Avoid sending confidential links through URL handlers.

Remove the extension in the browser first. The registration files are named `com.grabbit.desktop.json` under the NativeMessagingHosts folders for Google/Chrome, Microsoft Edge, BraveSoftware/Brave-Browser and Mozilla in your user Library/Application Support. The native host is in Grabbit/Host under the same support directory. Remove only those files if no longer needed.
