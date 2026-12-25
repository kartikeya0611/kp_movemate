/// The small web page that holds YouTube's player for one video.
enum YouTubePlayerPage {
    /// The name the page sends its messages to: `{type: "ready"}`, `{type: "offline"}` or `{type: "error", code: 100}`.
    static let messageHandler = "player"

    /// `videoID` and `origin` go into the page as they are, so they must come from the app, never from typed text.
    ///
    /// The page turns black only once the player is ready. Until then it is see-through, so the spinner behind it shows.
    /// YouTube learns which app is asking from the address the page is loaded with (its base URL). The referrer line only
    /// spells out the web view's default rule for passing that address on, which is the one YouTube recommends.
    static func html(videoID: String, origin: String) -> String {
        """
        <!DOCTYPE html>
        <html>
        <head>
        <meta name="viewport" content="width=device-width, initial-scale=1">
        <meta name="referrer" content="strict-origin-when-cross-origin">
        <style>
        html, body { margin: 0; height: 100%; overflow: hidden; background: transparent; }
        body.ready { background: black; }
        #player { display: block; width: 100%; height: 100%; border: 0; }
        </style>
        </head>
        <body>
        <div id="player"></div>
        <script>
        function send(message) {
            window.webkit.messageHandlers.\(messageHandler).postMessage(message);
        }
        // YouTube's script calls this by name when it has loaded.
        function onYouTubeIframeAPIReady() {
            new YT.Player("player", {
                width: "100%",
                height: "100%",
                videoId: "\(videoID)",
                playerVars: { playsinline: 1, rel: 0, origin: "\(origin)" },
                events: {
                    onReady: function (event) {
                        document.body.className = "ready";
                        // Muted first, so starting the video doesn't stop the user's music.
                        event.target.mute();
                        event.target.playVideo();
                        send({ type: "ready" });
                    },
                    onError: function (event) {
                        send({ type: "error", code: event.data });
                    }
                }
            });
        }
        </script>
        <script src="https://www.youtube.com/iframe_api" onerror="send({ type: 'offline' })"></script>
        </body>
        </html>
        """
    }
}
