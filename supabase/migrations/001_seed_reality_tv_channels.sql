-- =====================================================================
-- StreamX — Seed data: Reality TV channels
-- Placeholder HLS streams for reality shows. Admin can update URLs later
-- via the Live Manager screen.
--
-- NOTE: These are PLACEHOLDER URLs. Replace with actual stream endpoints
-- when available. For testing, use public HLS test streams or configure
-- your own streaming infrastructure.
-- =====================================================================

-- Reality TV / Live Entertainment channels
insert into public.live_channels (name, stream_url, channel_group, description, language, sort_order)
values
  (
    'Big Boss Season 20',
    'https://placeholder-stream.example.com/bigboss-s20/playlist.m3u8',
    'Reality TV',
    'India''s biggest reality show - Big Boss Season 20. 24/7 live feed from the house.',
    'Hindi',
    1
  ),
  (
    'The Traitors',
    'https://placeholder-stream.example.com/traitors/playlist.m3u8',
    'Reality TV',
    'The ultimate murder mystery competition. Faithfuls vs Traitors in a game of deception.',
    'English',
    2
  ),
  (
    'Roadies Rebirth',
    'https://placeholder-stream.example.com/roadies-rebirth/playlist.m3u8',
    'Reality TV',
    'MTV Roadies is back! The toughest reality show on Indian television.',
    'Hindi',
    3
  ),
  (
    'Khatron Ke Khiladi',
    'https://placeholder-stream.example.com/kkk/playlist.m3u8',
    'Reality TV',
    'Dare to compete. Contestants face their biggest fears in this action-packed reality show.',
    'Hindi',
    4
  ),
  (
    'Shark Tank India',
    'https://placeholder-stream.example.com/shark-tank-india/playlist.m3u8',
    'Reality TV',
    'Entrepreneurs pitch their business ideas to investor sharks. Live episodes and behind-the-scenes.',
    'Hindi',
    5
  ),
  (
    'Splitsvilla',
    'https://placeholder-stream.example.com/splitsvilla/playlist.m3u8',
    'Reality TV',
    'Where love meets strategy. Find your ideal match in this dating reality show.',
    'Hindi',
    6
  );

-- ---------------------------------------------------------------------
-- Admin notes:
-- 1. Update stream_url with real HLS/RTMP endpoints via Live Manager
-- 2. Add poster_url for channel thumbnails (recommended 16:9 aspect)
-- 3. Toggle is_active to hide channels temporarily
-- 4. Adjust sort_order to reorder channels in the UI
-- 
-- Example valid stream formats:
--   * HLS: https://your-cdn.com/stream/playlist.m3u8
--   * RTMP: rtmp://your-server.com/live/stream-key
--   * DASH: https://your-cdn.com/stream/manifest.mpd
-- ---------------------------------------------------------------------
