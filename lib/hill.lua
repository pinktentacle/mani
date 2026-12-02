-- the hillside's physics: the prayer wheels and their bells, the water
-- wheel, the wind and its wheel, the pilgrims who pass, the hours.
--
-- A wheel is a drum on an axle: a push gives it speed, its bearing takes
-- speed away, a little in proportion (the grease) and a little all the
-- time (the dry rub), so a wheel slows smoothly, then stops for good. A
-- big wheel is heavy: a push moves it less, but it turns for longer. An
-- arm on its top strikes the bell above once a turn (or more, if it has
-- more arms), as hard as the wheel is turning.

local H = {}

local TAU = 2 * math.pi

-- by size: how much a push turns it (rad/s for a full push), its grease
-- (1/s) and its dry rub (rad/s each second)
H.SIZES = {
  [0] = { kick = 4.6, visc = 0.07, dry = 0.16 },
  [1] = { kick = 3.2, visc = 0.05, dry = 0.10 },
  [2] = { kick = 2.3, visc = 0.035, dry = 0.065 },
}
H.MAX = 14 -- as fast as a hand can spin one (rad/s)

function H.wheel(size)
  local s = H.SIZES[size]
  return {
    theta = math.random() * TAU, omega = 0, size = size,
    kick = s.kick, visc = s.visc, dry = s.dry,
    pegs = 1, brake = false, hold_until = 0,
  }
end

function H.push(w, strength)
  w.omega = math.min(H.MAX, w.omega + w.kick * strength)
end

-- the arms that pass the bell between theta a and b (a <= b), each with
-- the fraction of the step where it passes
local function crossings(a, b, pegs, fn)
  local per = TAU / pegs
  local k0, k1 = math.floor(a / per), math.floor(b / per)
  for k = k0 + 1, k1 do
    fn((k * per - a) / (b - a))
  end
end

local function wrap(w)
  if w.theta > TAU then w.theta = w.theta - TAU * math.floor(w.theta / TAU) end
end

-- a wall wheel, dt seconds on from time t; strike(time, speed) for each arm
-- that reaches the bell
function H.step(w, t, dt, strike)
  local om0 = w.omega
  if om0 <= 0 and not w.brake then return end
  local dec = w.visc * om0 + w.dry
  if w.brake or t < w.hold_until then dec = dec + 7 + 2 * om0 end
  local om1 = math.max(0, om0 - dec * dt)
  local th0 = w.theta
  local th1 = th0 + 0.5 * (om0 + om1) * dt
  if th1 > th0 then
    crossings(th0, th1, w.pegs, function(f) strike(t + f * dt, om0 + (om1 - om0) * f) end)
  end
  w.theta, w.omega = th1, om1
  wrap(w)
end

-- the water wheel: the stream turns it towards a speed of its own, the
-- eddies making it lurch; a bell each turn, a paddle into the water eight
-- times a turn
function H.water(w, t, dt, flow, bell, paddle)
  w.turb = (w.turb or 0) + (-(w.turb or 0) * 0.6 * dt) + 0.25 * H.gauss() * math.sqrt(dt)
  local target = math.max(0, 0.3 + flow * 5.2 + w.turb * (0.3 + flow))
  local om0 = w.omega
  local om1 = om0 + (target - om0) * math.min(1, dt / 2.2)
  local th0 = w.theta
  local th1 = th0 + 0.5 * (om0 + om1) * dt
  if th1 > th0 then
    crossings(th0, th1, 1, function(f) bell(t + f * dt, om0 + (om1 - om0) * f) end)
    crossings(th0, th1, 8, function(f) paddle(t + f * dt, om1) end)
  end
  w.theta, w.omega = th1, om1
  wrap(w)
end

-- the wind: a wander around its mean (gusts come and go over seconds), and
-- now and then a stronger gust sweeping over the ridge
function H.wind(wd, dt, mean)
  wd.g = wd.g + (-wd.g / 4) * dt + 0.16 * (0.25 + mean) * H.gauss() * math.sqrt(dt)
  if math.random() < dt * (0.008 + 0.04 * mean) then
    wd.gust = math.max(wd.gust, 0.12 + 0.35 * math.random() * (0.4 + mean))
  end
  wd.gust = wd.gust * math.exp(-dt / 2.5)
  wd.u = math.max(0, math.min(1, mean + wd.g + wd.gust))
end

-- the wind wheel: cups on a drum; it needs a breeze to start
function H.windwheel(w, t, dt, u, bell)
  local target = math.max(0, u - 0.1) * 10
  local om0 = w.omega
  local om1 = om0 + (target - om0) * math.min(1, dt / 1.3)
  local th0 = w.theta
  local th1 = th0 + 0.5 * (om0 + om1) * dt
  if th1 > th0 then
    crossings(th0, th1, 1, function(f) bell(t + f * dt, om0 + (om1 - om0) * f) end)
  end
  w.theta, w.omega = th1, om1
  wrap(w)
end

-- a pilgrim walking the kora: right to left along the wall, the wheels on
-- the right hand, each one spun in passing (now and then one is missed)
function H.pilgrim(x_in, look)
  return {
    x = x_in, look = look or math.random(0, 1),
    speed = 6.5 + 2.5 * math.random(),
    strength = 0.65 + 0.6 * math.random(),
    skip = 0.08, next = nil, reach_until = 0, phase = 0, step_t = 0,
  }
end

-- walk dt; push(i, strength) as a wheel is reached, footstep() at each step
function H.walk(p, now, dt, xs, push, footstep)
  p.next = p.next or #xs
  p.x = p.x - p.speed * dt
  p.phase = p.phase + dt * p.speed / 1.3
  while p.next >= 1 and p.x <= xs[p.next] + 2 do
    if math.random() > p.skip then
      push(p.next, p.strength * (0.8 + 0.4 * math.random()))
      p.reach_until = now + 0.35
    end
    p.next = p.next - 1
  end
  if now >= p.step_t then
    footstep(p)
    p.step_t = now + 2.6 / p.speed
  end
end

-- the light of the hour: 0 at night, 1 by day
function H.light(hour)
  local v = 0.5 + 0.9 * math.sin((hour - 6) * math.pi / 12)
  return math.max(0, math.min(1, v))
end

-- the glow on the horizon around sunrise and sunset
function H.glow(hour)
  return math.max(0, 1 - math.abs(hour - 6.2) / 1.4) + math.max(0, 1 - math.abs(hour - 18.0) / 1.4)
end

-- where the sun (or the moon) is on its arc: f from 0 (rising) to 1 (setting)
function H.arc(sky, f)
  local x = sky.x0 + (sky.x1 - sky.x0) * f
  local y = sky.horizon - (sky.horizon - sky.top) * math.sin(f * math.pi)
  return x, y
end

function H.gauss()
  local u1, u2 = math.random(), math.random()
  return math.sqrt(-2 * math.log(u1 + 1e-12)) * math.cos(TAU * u2)
end

return H
