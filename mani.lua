-- mani
-- prayer wheels on a hillside
--
-- E1 a wheel E2 turn it
-- E3 the wind
-- K2 a pilgrim walks by
-- K3 push the wheel
--   (hold: your hand on it)
-- K1+E1 page
-- K1+E2 the stream
-- K1+E3 the hour
-- K1+K2 the horns
-- K1+K3 stop every wheel
--
-- grid: a row a wheel
-- midi: notes push wheels,
--   the bells go out

engine.name = "Mani"

local L = include("lib/layout")
local Hill = include("lib/hill")
local Splash = include("lib/splash")
local splash_t0 = nil      -- the opening plays until splash_t0 + Splash.DUR, or a key

local function splashing()
  return splash_t0 ~= nil and util.time() < splash_t0 + Splash.DUR
end
local function skip_splash()
  if splashing() then splash_t0 = nil; return true end
  return false
end

local g = grid.connect()
-- the grid's keys across and down: 8 x 8, 16 x 8 or 16 x 16
local function grid_size()
  local c, r = g.cols or 0, g.rows or 0
  return c > 0 and math.min(c, 16) or 16, r > 0 and math.min(r, 16) or 8
end
local m_in, m_out

local TAU = 2 * math.pi

-- ------------------------------------------------------------------------
-- the bells: eight on the wall, the water wheel's, the wind wheel's. With
-- the horns, each rings a harmonic of the horns' note, so the bells and
-- the far drone agree; as cast, each is a little off, as a smith leaves it.

local HARM = { 12, 8, 18, 10, 9, 20, 16, 24, 6, 30 }
local CAST = { 23, -41, 12, -18, 37, -9, 28, -33, 15, -27 }
local SPLIT = { 0.7, 0.5, 0.9, 0.6, 0.45, 1.0, 0.75, 1.1, 0.35, 1.2 }
local WATER, WINDB = 9, 10

local AMP = { bell = 0.12, horn = 0.42, step = 0.05, splash = 0.05, rumble = 0.5 }

local function pan_x(x) return util.clamp((x - 64) / 64 * 0.85, -0.9, 0.9) end

local function bell_hz(i)
  local f = params:get("horn_hz") * HARM[i]
  if params:get("tuning") == 2 then f = f * 2 ^ (CAST[i] / 1200) end
  return f
end

local function bell_pan(i)
  if i == WATER then return -0.8 end
  if i == WINDB then return pan_x(L.windwheel.x) end
  return pan_x(L.wheels[i].x)
end

local function retune()
  for i = 1, 10 do
    local f = bell_hz(i)
    local ring = util.clamp(2.5 + 2600 / f, 3, 10)
    if i == WATER then ring = 11 end
    engine.bell(i, f, ring, bell_pan(i), SPLIT[i])
  end
end

-- ------------------------------------------------------------------------
-- state

local wheels = {}
local water = { theta = 0, omega = 1.5, turb = 0 }
local windw = { theta = 0, omega = 0 }
local wind = { g = 0, gust = 0, u = 0.3 }
local pilgrims = {}
local next_pilgrim = 0
local hour = 9
local sel, sel_t = 1, 0
local page = 1
local PAGES = { "hillside", "wheels" }
local k1 = false
local k3_t, k3_i
local msg, msg_until
local bell_vis = {}       -- [i] = { t, a }: when a bell was struck, how hard
local horn_busy, horn_on = false, { false, false }
local smoke = {}
local sparkles = {}
local stars = {}
local grid_dirty = true

local function say(s, dur)
  msg = s
  msg_until = util.time() + (dur or 1.6)
end

-- the strokes waiting for their moment, in time order. The wheels are
-- worked out a little ahead; each stroke is sent when its time comes, from
-- the script's clock (it runs on the audio clock, so it keeps time even
-- when the page is in the background).
local queue = {}

local function sched(t, f)
  local i = #queue
  while i > 0 and queue[i].t > t do i = i - 1 end
  table.insert(queue, i + 1, { t = t, f = f })
end

local function dispatcher()
  while true do
    local e = queue[1]
    if not e then
      clock.sleep(0.004)
    else
      local w = e.t - util.time()
      if w > 0.0012 then
        clock.sleep(math.min(w - 0.0008, 0.02))
      else
        table.remove(queue, 1)
        e.f()
      end
    end
  end
end

-- MIDI out: each bell as a note
local function midi_bell(i, a, t)
  if not m_out or params:get("midi_out") < 2 then return end
  local note = util.clamp(math.floor(69 + 12 * math.log(bell_hz(i) / 440) / math.log(2) + 0.5), 0, 127)
  local vel = util.clamp(math.floor(20 + 107 * a), 1, 127)
  local ch = params:get("midi_ch")
  sched(t, function()
    m_out:note_on(note, vel, ch)
    clock.run(function()
      clock.sleep(0.4)
      m_out:note_off(note, 0, ch)
    end)
  end)
end

-- a bell struck by an arm turning at speed om (rad/s)
local function strike(i, om, t)
  local s = om / 6
  if s < 0.06 then return end -- too slow to swing the clapper
  local a = (0.15 + 0.85 * math.min(1, s) ^ 0.8)
  local amp = a * AMP.bell * params:get("bells_lvl")
  local hard = util.clamp(s, 0.05, 1)
  sched(t, function() engine.strike(i, amp, hard) end)
  bell_vis[i] = { t = t, a = math.min(1, a) }
  midi_bell(i, a, t)
end

local function splash(t, om)
  local a = AMP.splash * params:get("water_lvl") * (0.4 + 0.6 * math.min(1, om / 4)) * (0.6 + 0.4 * math.random())
  sched(t, function() engine.splash(a, -0.85) end)
end

local function footstep(p)
  local a = AMP.step * params:get("steps_lvl") * (0.7 + 0.6 * math.random())
  engine.step(a, pan_x(p.x))
end

local function push(i, strength)
  Hill.push(wheels[i], strength)
  grid_dirty = true
end

local function stop_all()
  local until_t = util.time() + 2.5
  for _, w in ipairs(wheels) do w.hold_until = until_t end
  say("every wheel still", 1.6)
end

local function spawn_pilgrim(asked)
  for _, p in ipairs(pilgrims) do
    if p.x > L.path.x_in - 14 then return end -- someone is just arriving
  end
  if #pilgrims >= 3 then return end
  pilgrims[#pilgrims + 1] = Hill.pilgrim(L.path.x_in)
  if asked then say("a pilgrim", 1.2) end
end

-- ------------------------------------------------------------------------
-- the horns: two dungchen on the monastery's roof, breathing in turn so the
-- drone never stops, one leaping to its upper note near the end

local function horn_call(asked)
  local mode = params:get("horns")
  if horn_busy or mode == 3 or (mode == 2 and not asked) then return end
  horn_busy = true
  say(asked and "the horns" or (hour < 12 and "the morning call" or "the evening call"), 2)
  clock.run(function()
    local f = params:get("horn_hz")
    local a = AMP.horn * params:get("horns_lvl")
    local detune = { 0, 0.35 }
    engine.horn(1, f, a, 0.3)
    horn_on[1] = true
    clock.sleep(1.5)
    engine.horn(2, f + detune[2], a * 0.9, 0.35)
    horn_on[2] = true
    local n = math.random(4, 6)
    local h = 1
    for k = 1, n do
      clock.sleep(5 + 3 * math.random())
      engine.horn(h, 0, 0, 0)
      horn_on[h] = false
      clock.sleep(1.2 + math.random())
      local up = k == n - 1
      engine.horn(h, f * (up and 2 or 1) + detune[h], a * (up and 0.75 or 1), up and 0.15 or 0.3)
      horn_on[h] = true
      h = 3 - h
    end
    clock.sleep(5)
    engine.horn(1, 0, 0, 0)
    engine.horn(2, 0, 0, 0)
    horn_on = { false, false }
    clock.sleep(4)
    horn_busy = false
  end)
end

-- ------------------------------------------------------------------------
-- the hillside, run a little ahead of the clock

local LOOK = 0.06
local DAY_MIN = { 0, 5, 10, 20, 40, 60, 1440 }
local DAY_NAMES = { "still", "5 min", "10 min", "20 min", "40 min", "an hour", "a whole day" }
local PILGRIM_EVERY = { 0, 75, 25 }

local function physics()
  local last = util.time()
  local tick = 0
  while true do
    clock.sleep(0.02)
    local now = util.time()
    local dt = math.min(0.1, now - last)
    last = now
    local t = now + LOOK
    tick = tick + 1

    Hill.wind(wind, dt, params:get("wind") / 100)
    local pegs = params:get("pegs")
    for i, w in ipairs(wheels) do
      w.pegs = pegs
      Hill.step(w, t, dt, function(tt, om) strike(i, om, tt) end)
    end
    Hill.water(water, t, dt, params:get("stream") / 100,
      function(tt, om) strike(WATER, om, tt) end,
      function(tt, om) splash(tt, om) end)
    Hill.windwheel(windw, t, dt, wind.u, function(tt, om) strike(WINDB, om, tt) end)

    -- the pilgrims
    local xs = {}
    for i, w in ipairs(L.wheels) do xs[i] = w.x end
    for i = #pilgrims, 1, -1 do
      local p = pilgrims[i]
      Hill.walk(p, now, dt, xs, push, footstep)
      if p.x < L.path.x_out - 6 then table.remove(pilgrims, i) end
    end
    local every = PILGRIM_EVERY[params:get("pilgrims")]
    if every > 0 and now > next_pilgrim then
      if next_pilgrim > 0 then spawn_pilgrim(false) end
      local night = Hill.light(hour) < 0.3
      next_pilgrim = now + every * (0.4 + 1.2 * math.random()) * (night and 4 or 1)
    end

    -- the hours
    local mins = DAY_MIN[params:get("day")]
    if mins > 0 then
      local h0 = hour
      hour = (hour + dt * 24 / (mins * 60)) % 24
      if (h0 < 6 and hour >= 6) or (h0 < 18.5 and hour >= 18.5) then horn_call(false) end
    end

    -- the sounds that never stop, a few times a second
    if tick % 5 == 0 then
      local spin = 0
      for _, w in ipairs(wheels) do spin = spin + w.omega / Hill.MAX end
      engine.rumble(math.min(1, spin) * AMP.rumble * params:get("bells_lvl"))
      engine.wind(wind.u, 0.5 * params:get("wind_lvl"))
      engine.stream(params:get("stream") / 100, 0.6 * params:get("water_lvl"))
    end
    if tick % 50 == 0 and mins > 0 then
      params:set("hour", hour, true)
    end
  end
end

-- ------------------------------------------------------------------------
-- drawing

local IMG = {}
local function img(name)
  if IMG[name] == nil then
    local ok, im = pcall(screen.load_png, norns.state.path .. "img/" .. name .. ".png")
    IMG[name] = ok and im or false
  end
  return IMG[name] or nil
end

local function lv(v) return util.clamp(math.floor(v + 0.5), 0, 15) end

local function draw_sky(lam, glow, now)
  local h = L.sky.horizon + 8
  for y = 0, h do
    local f = y / h
    local v = (0.3 + 3.2 * lam) * (1 - f) + (1 + 5.5 * lam + 2.5 * glow) * f
    screen.level(lv(v))
    screen.rect(0, y, 128, 1)
    screen.fill()
  end
  -- stars, when it is dark enough
  if lam < 0.4 then
    local k = 1 - lam / 0.4
    for _, s in ipairs(stars) do
      local tw = 0.6 + 0.4 * math.sin(now * s.r + s.p)
      local v = s.v * k * tw
      if v >= 1 then
        screen.level(lv(v))
        screen.pixel(s.x, s.y)
        screen.fill()
      end
    end
  end
  -- the sun by day, the moon by night, rising from behind the peaks
  if hour >= 5.6 and hour <= 18.4 then
    local x, y = Hill.arc(L.sky, (hour - 5.6) / 12.8)
    screen.level(15)
    screen.move(x + 2, y)
    screen.circle(x, y, 2)
    screen.fill()
  end
  if hour >= 18 or hour <= 6.2 then
    local f = ((hour - 18) % 24) / 12.2
    local x, y = Hill.arc(L.sky, f)
    screen.level(11)
    screen.move(x + 2, y)
    screen.circle(x, y, 2)
    screen.fill()
    screen.level(lv(0.3 + 3.2 * lam + 1))
    screen.move(x + 2.8, y - 0.6)
    screen.circle(x + 1.2, y - 0.6, 1.6)
    screen.fill()
  end
end

local FLAG_LV = { 4, 15, 7, 2, 12 } -- blue, white, red, green, yellow

local function draw_flags(lam, now)
  local u = wind.u
  local dim = 0.3 + 0.7 * lam
  for li, line in ipairs(L.flags) do
    -- the cord, swaying a little
    screen.level(lv(1 + 1.5 * lam))
    for k = 1, #line - 1 do
      local a, b = line[k], line[k + 1]
      local sa = math.sin(now * 0.9 + li + k * 0.4) * u * 0.6
      local sb = math.sin(now * 0.9 + li + (k + 1) * 0.4) * u * 0.6
      screen.move(a[1], a[2] + sa)
      screen.line(b[1], b[2] + sb)
      screen.stroke()
    end
    -- the flags: hanging down when it is calm, streaming out and snapping
    -- as the wind rises
    for k = 2, #line - 1 do
      local p = line[k]
      local sw = math.sin(now * 0.9 + li + k * 0.4) * u * 0.6
      local flap = math.sin(now * (2.5 + 13 * u) + k * 1.7 + li * 2.3)
      local dx = math.floor(u * 2.4 + flap * u + 0.5)
      local c = math.max(1, FLAG_LV[((k + li) % 5) + 1] * dim)
      if flap > 0.6 and u > 0.3 then c = c * 0.8 end
      local blown = u > 0.35
      screen.level(lv(c))
      if blown then
        screen.rect(math.floor(p[1]) + dx, math.floor(p[2] + sw), 3, 2)
      else
        screen.rect(math.floor(p[1]) + math.floor(dx / 2), math.floor(p[2] + sw) + 1, 2, 3)
      end
      screen.fill()
    end
  end
end

local function draw_windwheel(lam, now)
  local x, y = L.windwheel.x, L.windwheel.y
  -- the drum, its stripes turning
  local st = math.floor(windw.theta * 2) % 2
  screen.level(lv(3 + 6 * lam + st))
  screen.rect(x - 1, y, 3, 2)
  screen.fill()
  -- three cups on their arms
  for k = 0, 2 do
    local a = windw.theta + k * TAU / 3
    local cx, cy = x + 3 * math.cos(a), y - 1 + 0.8 * math.sin(a)
    screen.level(lv((math.sin(a) > 0 and 5 or 3) + 7 * lam))
    screen.pixel(math.floor(cx + 0.5), math.floor(cy + 0.5))
    screen.fill()
  end
  local v = bell_vis[WINDB]
  if v and now >= v.t and now - v.t < 0.15 then
    screen.level(15)
    screen.pixel(x + 2, y + 1)
    screen.fill()
  end
end

local function draw_water(lam, now)
  local W = L.water
  -- the paddles under the hut, turning through the gap
  for k = 0, 3 do
    local a = water.theta + k * TAU / 4
    if math.cos(a) > 0 then
      local px = W.x + math.floor(W.r * math.sin(a) + 0.5)
      screen.level(lv(3 + 6 * lam))
      screen.rect(px, W.y, 1, 2)
      screen.fill()
    end
  end
  -- the drum in the doorway, and its bell's glint
  local st = math.floor(water.theta * 3) % 3
  for dx = 0, 2 do
    screen.level(lv((dx == st and 4 or 2) + 4 * lam))
    screen.rect(11 + dx, 48, 1, 6)
    screen.fill()
  end
  local v = bell_vis[WATER]
  if v and now >= v.t and now - v.t < 0.2 then
    screen.level(13)
    screen.pixel(14, 48)
    screen.fill()
  end
  -- light on the running water
  local flow = params:get("stream") / 100
  for _, s in ipairs(sparkles) do
    s.x = s.x - (4 + 18 * flow) * (1 / 15)
    if s.x < -1 then
      s.x = W.x1 + math.random() * 4
      s.y = math.random(W.y0, W.y1)
    end
    local edge = 25 + (63 - s.y) // 3
    if s.x < edge - 1 then
      local tw = (math.sin(now * 7 + s.p) + 1) * 0.5
      local v2 = (2 + 3 * lam) + tw * (3 + 5 * lam)
      screen.level(lv(v2))
      screen.pixel(math.floor(s.x), s.y)
      screen.fill()
    end
  end
end

local function draw_wheel(i, w, lam, now)
  local o = L.wheels[i]
  local cx, top, rx, h = o.x, o.y, o.rx, o.h
  local base = 2.5 + 7 * lam
  -- the drum, shaded round
  for dx = -rx, rx do
    local c = math.sqrt(math.max(0, 1 - (dx / (rx + 0.6)) ^ 2))
    screen.level(lv(1 + (base - 1) * c))
    screen.rect(cx + dx, top + 1, 1, h - 2)
    screen.fill()
  end
  -- the mantra going round in gold: letters coming round the right side,
  -- crossing the front, going away on the left (clockwise from above)
  local fast = w.omega > 8
  for k = 0, 5 do
    local a = w.theta + k * TAU / 6
    local cz = -math.sin(a)
    if cz > 0.2 then
      local x = cx + math.floor(rx * math.cos(a) + 0.5)
      local v = (4 + 10 * lam) * (0.45 + 0.55 * cz)
      if fast then v = v * 0.55 end
      screen.level(lv(v))
      for yy = top + 2, top + h - 3, 2 do
        screen.pixel(x, yy + (k % 2))
      end
      screen.fill()
    end
  end
  -- the brass rims
  screen.level(lv(3 + 8 * lam))
  screen.rect(cx - rx, top, 2 * rx + 1, 1)
  screen.rect(cx - rx, top + h - 1, 2 * rx + 1, 1)
  screen.fill()
  -- the arms on top, turning; one reaches the bell each time it comes round
  for k = 0, w.pegs - 1 do
    local a = w.theta + k * TAU / w.pegs
    local ax = cx + math.floor((rx + 1) * math.cos(a) + 0.5)
    local front = -math.sin(a) > 0
    screen.level(lv((front and 6 or 3) + 6 * lam))
    screen.pixel(ax, top - 1)
    screen.fill()
  end
end

local function draw_bell(i, lam, now)
  local bx, by = L.wheels[i].bell[1], L.wheels[i].bell[2]
  local v = bell_vis[i]
  local age = (v and now >= v.t) and (now - v.t) or 99
  local swing = 0
  if age < 3 then swing = math.floor(1.4 * v.a * math.sin(age * 13) * math.exp(-age * 2.0) + 0.5) end
  local x = bx + swing
  local c = 4 + 8 * lam
  screen.level(lv(c))
  screen.pixel(x, by)
  screen.rect(x - 1, by + 1, 3, 1)
  screen.fill()
  if age < 0.12 then
    screen.level(15)
    screen.pixel(x, by)
    screen.fill()
  end
end

local function draw_pilgrims(lam, now)
  local im = img("pilgrim")
  if not im then return end
  local pw, ph = L.pilgrim.w, L.pilgrim.h
  for _, p in ipairs(pilgrims) do
    if p.x > L.path.x_out and p.x < 131 then
      local row = p.look + ((lam < 0.35) and 2 or 0)
      local f = (now < p.reach_until) and 4 or (math.floor(p.phase) % 4)
      screen.display_image_region(im, f * pw, row * ph, pw, ph, math.floor(p.x) - 4, L.path.y - ph + 1)
    end
  end
end

local function draw_monastery(lam, now)
  local M = L.monastery
  -- butter lamps in the windows at night
  if lam < 0.3 then
    for k, p in ipairs(M.lamps) do
      if math.random() < 0.25 then
        screen.level(lv(7 + math.random() * 5))
        screen.pixel(p[1] + (k % 2), p[2])
        screen.fill()
      end
    end
  end
  -- the horn players on the roof while the horns sound
  for i = 1, 2 do
    if horn_busy then
      local x, y, d = M.horns[i][1], M.horns[i][2], M.horns[i][3]
      screen.level(lv(2 + 4 * lam))
      screen.rect(x, y - 2, 1, 2)
      screen.fill()
      screen.level(lv((horn_on[i] and 6 or 3) + 6 * lam))
      screen.move(x + d, y - 1)
      screen.line(x + d * 6, y + 2)
      screen.stroke()
    end
  end
  -- juniper smoke from the burner in the morning, drifting with the wind
  local morning = hour > 5.5 and hour < 10
  if morning and #smoke < 14 and math.random() < 0.2 then
    smoke[#smoke + 1] = { x = M.sang[1], y = M.sang[2], age = 0 }
  end
  for i = #smoke, 1, -1 do
    local s = smoke[i]
    s.age = s.age + 1 / 15
    s.y = s.y - 0.18
    s.x = s.x + (0.05 + wind.u * 0.5) + math.sin(s.age * 2 + i) * 0.08
    if s.age > 4 or s.y < 2 then
      table.remove(smoke, i)
    else
      screen.level(lv((2 + 5 * lam) * (1 - s.age / 4)))
      screen.pixel(math.floor(s.x), math.floor(s.y))
      screen.fill()
    end
  end
end

local function draw_hillside(now)
  local lam = Hill.light(hour)
  draw_sky(lam, Hill.glow(hour), now)
  local k = util.clamp(math.floor(lam * 4 + 0.5), 0, 4)
  local bg = img("hill" .. k)
  if bg then screen.display_image(bg, 0, 0) end
  draw_monastery(lam, now)
  draw_flags(lam, now)
  draw_windwheel(lam, now)
  draw_water(lam, now)
  for i, w in ipairs(wheels) do
    draw_wheel(i, w, lam, now)
    draw_bell(i, lam, now)
  end
  draw_pilgrims(lam, now)
  -- which wheel E2 turns
  local o = L.wheels[sel]
  local recent = now - sel_t < 2
  screen.level(recent and 15 or 6)
  screen.pixel(o.x, 60)
  if recent then
    screen.pixel(o.x - 1, 61)
    screen.pixel(o.x + 1, 61)
  end
  screen.fill()
end

-- the wheels page: each one a dial, its arm going round
local function hour_word(h)
  if h < 4.5 or h >= 21 then return "night" end
  if h < 7 then return "dawn" end
  if h < 11 then return "morning" end
  if h < 14 then return "midday" end
  if h < 17.5 then return "afternoon" end
  return "dusk"
end

local function wind_word(v)
  if v < 8 then return "calm" end
  if v < 30 then return "a breeze" end
  if v < 60 then return "wind" end
  if v < 85 then return "strong wind" end
  return "a gale"
end

local function draw_dials(now)
  local weather = hour_word(hour) .. ", " .. wind_word(params:get("wind"))
  local room = 120 - screen.text_extents(weather)
  screen.level(15)
  screen.move(2, 7)
  if room > 45 then screen.text("the wheels") elseif room > 27 then screen.text("wheels") end
  screen.level(5)
  screen.move(126, 7)
  screen.text_right(weather)
  local list = {}
  for i, w in ipairs(wheels) do list[i] = { w = w, pegs = w.pegs, name = tostring(i) } end
  list[WATER] = { w = water, pegs = 1, name = "water" }
  list[WINDB] = { w = windw, pegs = 1, name = "wind" }
  for i, d in ipairs(list) do
    local col, row = (i - 1) % 5, (i - 1) // 5
    local x, y = 13 + col * 25.5, 22 + row * 25
    local r = 7
    local v = bell_vis[i]
    local hit = v and now >= v.t and now - v.t < 0.18
    screen.level(i == sel and 9 or 3)
    screen.move(x + r, y)
    screen.circle(x, y, r)
    screen.stroke()
    -- the bell's place at the top of the dial
    screen.level(hit and 15 or 4)
    screen.rect(x - 1, y - r - 2, 3, 2)
    screen.fill()
    -- the arms
    for k = 0, d.pegs - 1 do
      local a = d.w.theta + k * TAU / d.pegs
      screen.level(d.w.omega > 0.05 and 13 or 5)
      screen.move(x, y)
      screen.line(x + (r - 1) * math.sin(a), y - (r - 1) * math.cos(a))
      screen.stroke()
    end
    -- turns a minute (the water and the wind wheels by name)
    local rpm = d.w.omega / TAU * 60
    local label = (i > 8) and d.name or (rpm > 0.5 and string.format("%d/m", math.floor(rpm + 0.5)) or "-")
    screen.level((rpm > 0.5 or i > 8) and 8 or 3)
    screen.move(x, y + r + 7)
    screen.text_center(label)
  end
end

function redraw()
  if splashing() then
    Splash.draw(util.time() - splash_t0)
    screen.update()
    return
  end
  screen.clear()
  screen.aa(0)
  screen.font_face(1)
  screen.font_size(8)
  local now = util.time()
  if page == 1 then draw_hillside(now) else draw_dials(now) end
  if msg and now < msg_until then
    local w = screen.text_extents(msg)
    local x = 64 - w // 2
    local y = 7
    if page == 2 then y = 63 end
    screen.level(0)
    screen.rect(x - 3, y - 7, w + 6, 9)
    screen.fill()
    screen.level(15)
    screen.rect(x - 3, y - 7, w + 6, 9)
    screen.stroke()
    screen.move(x, y)
    screen.text(msg)
  end
  for i = 1, #PAGES do
    screen.level(i == page and 15 or 3)
    screen.rect(127 - (#PAGES - i) * 3, 0, 2, 1)
    screen.fill()
  end
  screen.update()
end

-- ------------------------------------------------------------------------
-- the grid: a row a wheel, its arm going round across the row; press along
-- it to push (further right, harder), hold the last key to keep it still.
-- Sixteen rows: two a wheel, the arm goes along one and comes back by the other

local function grid_redraw()
  if not g or not g.device then return end
  g:all(0)
  if splashing() then
    local cols, rows = grid_size()
    Splash.grid(g, util.time() - splash_t0, cols, rows)
    g:refresh()
    return
  end
  local now = util.time()
  local cols, rows = grid_size()
  local h = math.max(1, rows // #wheels)
  for i, w in ipairs(wheels) do
    local y0 = (i - 1) * h
    if i == sel then
      for x = 1, cols - 1 do
        for y = y0 + 1, y0 + h do g:led(x, y, 1) end
      end
    end
    if w.omega > 0.05 then
      local x, y = Splash.grid_arm((w.theta % TAU) / TAU, cols, h)
      g:led(x, y0 + y, 4 + math.floor(11 * math.min(1, w.omega / 8)))
    end
    local v = bell_vis[i]
    local rung = v and now >= v.t and now - v.t < 0.15
    for y = y0 + 1, y0 + h do g:led(cols, y, rung and 15 or (w.brake and 8 or 2)) end
  end
  g:refresh()
end

local function grid_key(x, y, z)
  if z == 1 and skip_splash() then return end
  local cols, rows = grid_size()
  local i = (y - 1) // math.max(1, rows // #wheels) + 1
  local w = wheels[i]
  if not w then return end
  if x == cols then
    w.brake = z == 1
  elseif z == 1 then
    sel, sel_t = i, util.time()
    push(i, 1.4 * x / (cols - 1))
  end
  grid_dirty = true
end

-- ------------------------------------------------------------------------
-- MIDI: a note pushes a wheel (as hard as it is played)

local function midi_event(data)
  local m = midi.to_msg(data)
  if params:get("midi_ch_in") > 1 and m.ch and m.ch ~= params:get("midi_ch_in") - 1 then return end
  if m.type == "note_on" and m.vel > 0 then
    local i = (m.note % 8) + 1
    push(i, 1.4 * m.vel / 127)
  elseif m.type == "cc" then
    if m.cc == 1 then
      params:set("wind", math.floor(m.val / 127 * 100))
    elseif m.cc == 2 then
      params:set("stream", math.floor(m.val / 127 * 100))
    end
  end
end

-- ------------------------------------------------------------------------
-- controls

local function turn(i, d)
  local w = wheels[i]
  if d > 0 then
    Hill.push(w, 0.22 * d)
  else
    w.omega = w.omega * (0.75 ^ (-d))
  end
  grid_dirty = true
end

function enc(n, d)
  if skip_splash() then return end
  if k1 then
    if n == 1 then
      page = util.clamp(page + d, 1, #PAGES)
    elseif n == 2 then
      params:delta("stream", d * 2)
      say("the stream: " .. params:get("stream") .. "%", 1)
    elseif n == 3 then
      params:delta("hour", d)
      hour = params:get("hour")
      say(hour_word(hour) .. string.format(" %d:%02d", math.floor(hour), math.floor((hour % 1) * 60)), 1)
    end
    return
  end
  if n == 1 then
    sel = util.clamp(sel + d, 1, #wheels)
    sel_t = util.time()
  elseif n == 2 then
    turn(sel, d)
  elseif n == 3 then
    params:delta("wind", d * 2)
    say(wind_word(params:get("wind")), 0.8)
  end
end

function key(n, z)
  if z == 1 and n > 1 and skip_splash() then return end
  if n == 1 then
    k1 = z == 1
    return
  end
  if k1 then
    if z == 1 then
      if n == 2 then horn_call(true) else stop_all() end
    end
    return
  end
  if n == 2 and z == 1 then
    spawn_pilgrim(true)
  elseif n == 3 then
    if z == 1 then
      local t0, i = util.time(), sel
      k3_t, k3_i = t0, i
      clock.run(function()
        clock.sleep(0.3)
        if k3_t == t0 then
          wheels[i].brake = true
          say("your hand on it", 1)
        end
      end)
    elseif k3_i then
      local w = wheels[k3_i]
      k3_t = nil
      if w.brake then
        w.brake = false
      else
        push(k3_i, 1.0)
      end
      k3_i = nil
    end
  end
end

-- ------------------------------------------------------------------------
-- params and init

local function data_path() return _path.data .. "mani/state.pset" end

local function add_params()
  params:add_separator("mani", "the hillside")
  params:add_number("wind", "wind", 0, 100, 30, function(p) return wind_word(p:get()) end)
  params:add_number("stream", "the stream", 0, 100, 45, function(p) return p:get() .. "%" end)
  params:add_control("hour", "the hour", controlspec.new(0, 24, "lin", 0, 9, "h", 0.25 / 24))
  params:set_action("hour", function(v) hour = v end)
  params:add_option("day", "a day lasts", DAY_NAMES, 4)
  params:add_option("pilgrims", "pilgrims", { "none", "now and then", "many" }, 2)
  params:add_option("horns", "the horns", { "at dawn and dusk", "when called", "never" }, 1)

  params:add_separator("mani_bells", "the bells")
  params:add_option("tuning", "tuning", { "with the horns", "as cast" }, 1)
  params:set_action("tuning", function() retune() end)
  params:add_control("horn_hz", "the horns' note", controlspec.new(45, 75, "lin", 0.1, 57, "Hz"))
  params:set_action("horn_hz", function() retune() end)
  params:add_option("pegs", "strikes a turn", { "1", "2", "3" }, 1)

  params:add_separator("mani_sound", "the sound")
  params:add_control("bells_lvl", "bells", controlspec.new(0, 1.5, "lin", 0.01, 1))
  params:add_control("water_lvl", "water", controlspec.new(0, 1.5, "lin", 0.01, 1))
  params:add_control("wind_lvl", "wind", controlspec.new(0, 1.5, "lin", 0.01, 1))
  params:add_control("horns_lvl", "horns", controlspec.new(0, 1.5, "lin", 0.01, 1))
  params:add_control("steps_lvl", "footsteps", controlspec.new(0, 1.5, "lin", 0.01, 1))
  params:add_control("valley", "the valley's echo", controlspec.new(0, 1, "lin", 0.01, 0.35))
  params:set_action("valley", function(v) engine.valley(v) end)
  params:add_control("level", "level", controlspec.new(0, 1.5, "lin", 0.01, 1))
  params:set_action("level", function(v) engine.level(v) end)

  params:add_separator("mani_midi", "midi")
  params:add_number("midi_in", "midi in", 1, 16, 1)
  params:set_action("midi_in", function(v)
    m_in = midi.connect(v)
    m_in.event = midi_event
  end)
  params:add_option("midi_ch_in", "in channel", { "all", "1", "2", "3", "4", "5", "6", "7", "8", "9", "10", "11", "12", "13", "14", "15", "16" }, 1)
  params:add_option("midi_out", "midi out", { "off", "the bells" }, 1)
  params:add_number("midi_out_dev", "out device", 1, 16, 1)
  params:set_action("midi_out_dev", function(v) m_out = midi.connect(v) end)
  params:add_number("midi_ch", "out channel", 1, 16, 1)
end

function init()
  splash_t0 = util.time()
  for i, o in ipairs(L.wheels) do wheels[i] = Hill.wheel(o.size) end
  for _ = 1, 40 do
    stars[#stars + 1] = { x = math.random(0, 127), y = math.random(0, 24), v = 2 + math.random() * 7,
      r = 0.5 + math.random() * 2, p = math.random() * TAU }
  end
  for _ = 1, 14 do
    sparkles[#sparkles + 1] = { x = math.random() * L.water.x1, y = math.random(L.water.y0, L.water.y1),
      p = math.random() * TAU }
  end
  add_params()
  if util.file_exists(data_path()) then params:read(data_path()) end
  hour = params:get("hour")
  retune()
  engine.valley(params:get("valley"))
  engine.level(params:get("level"))
  m_in = midi.connect(params:get("midi_in"))
  m_in.event = midi_event
  m_out = midi.connect(params:get("midi_out_dev"))
  g.key = grid_key
  next_pilgrim = util.time() + 6
  clock.run(dispatcher)
  clock.run(physics)
  clock.run(function()
    while true do
      -- smooth for the splash, then at the usual pace
      clock.sleep(splashing() and (1 / 30) or (1 / 15))
      redraw()
      grid_redraw()
    end
  end)
  say("K2: a pilgrim", Splash.DUR + 3)
end

function cleanup()
  util.make_dir(_path.data .. "mani")
  params:set("hour", hour, true)
  params:write(data_path())
end
