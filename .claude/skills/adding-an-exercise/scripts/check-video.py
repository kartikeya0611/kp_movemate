#!/usr/bin/env python3
"""Finds and checks a YouTube video for an exercise. Standard library only; saves no video.

  check-video.py search "bulgarian split squat renaissance periodization"
  check-video.py VIDEO_ID [folder]   details, and three still frames to look at if a folder is given
"""
import json
import re
import sys
import urllib.error
import urllib.parse
import urllib.request
from pathlib import Path


def get(url):
    request = urllib.request.Request(url, headers={"User-Agent": "Mozilla/5.0", "Accept-Language": "en"})
    with urllib.request.urlopen(request, timeout=20) as answer:
        return answer.read()


def page_data(url, name):
    """The JSON a YouTube page carries in the variable `name`."""
    text = get(url).decode()
    start = re.search(rf"{name}\s*=\s*", text)
    if not start:
        sys.exit(f"check-video: no {name} on the page (a consent or block page?)")
    return json.JSONDecoder().raw_decode(text, start.end())[0]


def renderers(node):
    if isinstance(node, dict):
        if "videoRenderer" in node:
            yield node["videoRenderer"]
        for value in node.values():
            yield from renderers(value)
    elif isinstance(node, list):
        for value in node:
            yield from renderers(value)


def search(words):
    data = page_data("https://www.youtube.com/results?search_query=" + urllib.parse.quote(words), "ytInitialData")
    for video in list(renderers(data))[:10]:
        print(video["videoId"], video.get("lengthText", {}).get("simpleText", "?"),
              video.get("viewCountText", {}).get("simpleText", "?"),
              video["ownerText"]["runs"][0]["text"], video["title"]["runs"][0]["text"], sep=" | ")


def check(video, folder):
    if not re.fullmatch(r"[A-Za-z0-9_-]{11}", video):
        sys.exit("check-video: a video ID is 11 letters, digits, - or _")
    page = f"https://www.youtube.com/watch?v={video}"
    try:
        # YouTube answers this only for a video that exists, is public and may be embedded.
        get("https://www.youtube.com/oembed?format=json&url=" + urllib.parse.quote(page))
    except urllib.error.HTTPError as error:
        sys.exit(f"check-video: NOT USABLE, oEmbed answered {error.code} (missing, private or embedding off)")
    player = page_data(page, "ytInitialPlayerResponse")
    status = player.get("playabilityStatus", {})
    details = player.get("videoDetails", {})
    heights = [f.get("height", 0) for f in player.get("streamingData", {}).get("adaptiveFormats", [])]
    print("title:  ", details.get("title"))
    print("channel:", details.get("author"))
    print("length: ", details.get("lengthSeconds"), "s")
    print("views:  ", details.get("viewCount"))
    print("height: ", max(heights, default="unknown"))
    print("status: ", status.get("status"), "| embeddable:", status.get("playableInEmbed"))
    if folder:
        Path(folder).mkdir(parents=True, exist_ok=True)
        for number in (1, 2, 3):
            still = Path(folder) / f"{video}-{number}.jpg"
            still.write_bytes(get(f"https://i.ytimg.com/vi/{video}/hq{number}.jpg"))
            print("still:  ", still)


if len(sys.argv) == 3 and sys.argv[1] == "search":
    search(sys.argv[2])
elif len(sys.argv) in (2, 3):
    check(sys.argv[1], sys.argv[2] if len(sys.argv) == 3 else None)
else:
    sys.exit(__doc__)
