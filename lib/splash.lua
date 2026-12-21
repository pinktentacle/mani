-- the opening: a prayer wheel seen close, spinning, the title written on
-- its drum among the mantra's gold marks; its arm strikes the bell once a
-- turn, hard at first, then softer as the bearing takes the speed away,
-- until the wheel stops with the title facing you. Silent; any key skips
-- it.

local Title = include("lib/title")

local S = {}

S.DUR = 3.3
local WORD = "mani"
local SC = 3
local TY = 13                   -- the title's ascender line
local CX, R = 64, 44            -- the drum: its axle and radius
local TOP, BOT = 9, 39          -- its brass rims
local SPIN, STOP = 13.5, 2.1    -- how far it turns (radians), and when it stops
local LAST = 1.8                -- the arm's last stroke on the bell
local BX = 112                  -- the bell, hanging by the drum's right side
local SUB0 = 2.35

local function ease(x) x = util.clamp(x, 0, 1); return 1 - (1 - x) ^ 3 end
local function lv(x) return util.clamp(math.floor(x + 0.5), 0, 15) end

-- the same wheels every time
local function hash(i, k)
  local h = math.sin(i * 12.9898 + k * 78.233) * 43758.5453
  return h - math.floor(h)
end

-- where the drum is: how far it still has to turn to bring the title to
-- the front, and how fast it turns; it slows evenly to a stop
local function turn(t)
  if t >= STOP then return 0, 0 end
  local u = 1 - t / STOP
  return -SPIN * u * u, 2 * SPIN / STOP * u
end

local cells, x0, marks, peg, strikes
local function layout()
  if cells then return end
  cells = Title.cell_list(WORD, SC)
  local w = Title.cells(WORD) * SC
  x0 = math.floor(64 - w / 2)
  -- each cell's place round the drum, from the title's middle
  for _, c in ipairs(cells) do c.u = x0 + c[1] + SC / 2 - CX end
  -- the mantra's marks all round, but where the title is
  marks = {}
  for j = 0, 15 do
    local p = j / 16 * 2 * math.pi
    local q = (p + math.pi) % (2 * math.pi) - math.pi
    if math.abs(q) > w / 2 / R + 0.2 then marks[#marks + 1] = { p = p, j = j } end
  end
  -- the arm sits where it strikes the bell for the last time just before
  -- the wheel stops; it struck it once each turn before that
  local th = turn(LAST)
  peg = math.pi / 2 + th
  strikes = {}
  while th >= -SPIN do
    local t = STOP * (1 - math.sqrt(-th / SPIN))
    local _, om = turn(t)
    table.insert(strikes, 1, { t = t, a = math.min(1, om / 10) ^ 0.8 })
    th = th - 2 * math.pi
  end
end

local function bell(t, l)
  -- the latest stroke sets it swinging
  local last
  for _, s in ipairs(strikes) do if t >= s.t then last = s end end
  local age = last and (t - last.t) or 99
  local x = BX
  if last then x = BX + math.floor(2 * last.a * math.sin(age * 13) * math.exp(-age * 2.5) + 0.5) end
  screen.level(lv(4 * l))
  screen.move(BX + 0.5, 0)
  screen.line(x + 0.5, 3)
  screen.stroke()
  screen.level(lv((9 + 6 * math.exp(-age / 0.12)) * l))
  screen.rect(x - 1, 3, 3, 1)
  screen.rect(x - 2, 4, 5, 2)
  screen.rect(x - 3, 6, 7, 1)
  screen.fill()
end

function S.draw(t)
  layout()
  screen.clear()
  screen.aa(0)
  screen.line_width(1)
  local fade = 1
  if t > S.DUR - 0.4 then fade = util.clamp((S.DUR - t) / 0.4, 0, 1) end
  local open = util.clamp(t / 0.2, 0, 1) * fade
  local th, om = turn(t)
  -- spinning fast, its marks blur; stopped, the drum steps back behind the title
  local blur = 1 / (1 + om / 8)
  local dim = 1 - 0.4 * ease((t - STOP) / 0.5)
  -- the axle, its finial, its post and the plinth it stands on
  screen.level(lv(6 * open))
  screen.rect(CX - 1, 1, 3, 2)
  screen.rect(CX, 3, 1, TOP - 3)
  screen.rect(CX - 1, BOT + 1, 3, 6)
  screen.fill()
  screen.level(lv(4 * open))
  screen.rect(CX - 10, BOT + 7, 21, 2)
  screen.fill()
  -- the bell's ring spreading over the hillside, behind the wheel (over
  -- the drum, a fading ring would show darker than the drum)
  for _, s in ipairs(strikes) do
    local a = t - s.t
    if a >= 0 and a < 0.6 then
      local r = 4 + a * 70
      screen.level(lv(8 * s.a * (1 - a / 0.6) * fade))
      screen.move(BX + r, 5)
      screen.circle(BX, 5, r)
      screen.stroke()
    end
  end
  -- the drum, shaded round
  for dx = -R, R do
    local c = math.sqrt(math.max(0, 1 - (dx / (R + 0.6)) ^ 2))
    screen.level(lv((1 + 4 * c) * dim * open))
    screen.rect(CX + dx, TOP + 1, 1, BOT - TOP - 1)
    screen.fill()
  end
  -- the mantra going round in gold: coming round the right side, crossing
  -- the front, going away on the left
  for _, m in ipairs(marks) do
    local ph = m.p - th
    local cz = math.cos(ph)
    if cz > 0.15 then
      local x = CX + math.floor(R * math.sin(ph) + 0.5)
      screen.level(lv((3 + 8 * cz) * blur * dim * open))
      for yy = TOP + 3, BOT - 3, 2 do screen.rect(x, yy + (m.j % 2), 1, 1) end
      screen.fill()
    end
  end
  -- the title going round with it, flattening out as the wheel comes to rest
  local flat = ease((t - (STOP - 0.4)) / 0.4)
  for _, c in ipairs(cells) do
    local ph = c.u / R - th
    local cz = math.cos(ph)
    if cz > 0.05 then
      local x = CX + R * math.sin(ph)
      local w = SC * cz
      local l = (5 + 10 * cz) * (0.5 + 0.5 * blur)
      x = x + (CX + c.u - x) * flat
      w = w + (SC - w) * flat
      l = l + (15 - l) * flat
      screen.level(lv(l * open))
      screen.rect(math.floor(x - w / 2 + 0.5), TY + c[2], math.max(1, math.floor(w + 0.5)), SC)
      screen.fill()
    end
  end
  -- the brass rims
  screen.level(lv(9 * open))
  screen.rect(CX - R - 1, TOP, 2 * R + 3, 1)
  screen.rect(CX - R - 1, BOT, 2 * R + 3, 1)
  screen.fill()
  -- the arm on top, turning with the drum
  local pp = peg - th
  screen.level(lv(((math.cos(pp) > 0) and 10 or 4) * open))
  screen.rect(CX + math.floor((R + 1) * math.sin(pp) + 0.5), TOP - 3, 1, 3)
  screen.fill()
  bell(t, open)
  -- the line under it
  if t > SUB0 then
    screen.font_face(1)
    screen.font_size(8)
    screen.level(lv(util.clamp((t - SUB0) / 0.35, 0, 1) * 10 * fade))
    screen.move(64, 63)
    screen.text_center("spin a wheel and it rings")
  end
end

-- where a wheel's arm is on the grid, u (0..1) round from its bell: along
-- its row up to the last key but one, or along the first of its two rows and
-- back by the second
function S.grid_arm(u, cols, h)
  local n = (cols - 1) * h
  local p = math.floor(u * n) % n
  if p < cols - 1 then return p + 1, 1 end
  return n - p, 2
end

-- the grid: a row (or two) a wheel, as in the script; each was pushed once
-- and slows at its own pace, its bell (the last key) lit once a turn
function S.grid(g, t, cols, rows)
  local fade = util.clamp(S.DUR - t, 0, 1)
  local h = math.max(1, rows // 8)
  for y = 1, 8 do
    local T = 1.6 + hash(y, 1) * 1.3
    local turns = 1.2 + hash(y, 2) * 1.6
    local u = math.min(1, t / T)
    local th = turns * (1 - (1 - u) ^ 2)
    local om = 2 * turns / T * (1 - u)
    local x, row = S.grid_arm(th % 1, cols, h)
    g:led(x, (y - 1) * h + row, lv((2 + 4 * math.min(1, om / 1.5)) * fade))
    local n = math.floor(th)
    if n >= 1 and t - T * (1 - math.sqrt(1 - n / turns)) < 0.15 then
      for r = (y - 1) * h + 1, y * h do g:led(cols, r, lv(6 * fade)) end
    end
  end
end

return S
