// Engine_Mani — prayer wheels on a hillside.
//
// Ten bells, one for each wheel: a small bronze bell rings with its own
// inharmonic modes, and each mode of a round bell is a pair split by the
// bell's slight unevenness, so it beats (the slow "wah" of Himalayan
// bronze). Each bell is one voice that keeps ringing when struck again,
// as a real bell does, and sleeps when silent.
//
// The stream is its bubbles: each one rings at the Minnaert frequency of
// its size (3.26 kHz for a bubble a millimetre across, lower for bigger
// ones), damped as van den Doel measured, rising a little in pitch as it
// floats up. The wind is noise through the ridge, and the flags flapping
// faster as it blows harder. The horns are the monastery's dungchen: a
// lip buzzing in a long copper tube, rough and very low, far away.
//
//   bell(i, freq, ring, pan, split)  set up bell i (1-10)
//   strike(i, amp, hard)             strike it: hard 0-1, a slow arm to a fast one
//   splash(amp, pan)                 a paddle into the water
//   step(amp, pan)                   a footstep on the gravel
//   rumble(level)                    the wheels turning on their axles
//   stream(flow, level)              the stream (flow 0-1)
//   wind(u, level)                   the wind (u 0-1)
//   horn(i, freq, amp, growl)        horn 1 or 2; amp 0 lets it go
//   valley(x), level(x)

Engine_Mani : CroneEngine {
	var grp, near, far, master, bells, horns, stream, wind, rumble;

	*new { arg context, doneCallback;
		^super.new(context, doneCallback);
	}

	alloc {
		var s = context.server;

		// a bell: five modes, each a beating pair; the stroke's contact time
		// sets the colour (a slow arm only nudges the clapper)
		SynthDef(\mani_bell, {
			var freq = \freq.kr(600), ring = \ring.kr(6), pan = \pan.kr(0), split = \split.kr(0.7);
			var trig = \t_strike.tr(0), amp = \amp.kr(0.1), hard = \hard.kr(0.5);
			var t = T2A.ar(trig);
			var contact = 0.0016 - (hard * 0.0012), att = contact * 0.25;
			var pulse = Decay2.ar(t, att, contact) * (6.908 / ((contact - att) * SampleRate.ir)) * amp;
			var ratios = [1, 2.71, 5.15, 8.4, 12.3];
			var bright = 0.35 + (0.65 * hard);
			var ramps = [1, 0.55, 0.3, 0.15, 0.08] * [1, bright, bright.squared, bright.cubed, bright ** 4];
			var decs = [1, 0.55, 0.3, 0.18, 0.1] * ring;
			var beats = [0.6, 1.3, 2.1, 3.0, 4.2] * split;
			var fs = (ratios * freq).min(16000);
			var a = Mix(Ringz.ar(pulse * ramps, fs, decs));
			var b = Mix(Ringz.ar(pulse * ramps, (fs + beats).min(16000), decs));
			// the arm's knock on the clapper
			var knock = BPF.ar(WhiteNoise.ar(1), 1700, 1.2) * Decay2.ar(t, 0.0004, 0.012) * amp * 0.6;
			var sig = ((a + b) * 0.5) + knock;
			// (Amplitude.kr on an audio input runs its times 64 times too fast)
			DetectSilence.kr(A2K.kr(Amplitude.ar(sig, 0.01, 0.3)) + Trig1.kr(trig, 0.2), 0.00003, 0.4, doneAction: 1);
			Out.ar(\out.kr(0), Pan2.ar(sig, pan));
		}).add;

		// a paddle slapping into the stream: a splash and a few bubbles
		SynthDef(\mani_splash, {
			var amp = \amp.kr(0.1), pan = \pan.kr(-0.8);
			var env = EnvGen.ar(Env.perc(0.002, 0.09, 1, -6), doneAction: 2);
			var slap = BPF.ar(WhiteNoise.ar(1), 1300, 1.4) * env;
			var thump = SinOsc.ar(170 * EnvGen.ar(Env([1.3, 1], [0.04]))) * EnvGen.ar(Env.perc(0.001, 0.05));
			var bub = Mix.fill(3, {
				var f = Rand(500, 1800), at = Rand(0.005, 0.06);
				SinOsc.ar(f * EnvGen.ar(Env([1, 1, 1.08], [at, 0.06]))) * EnvGen.ar(Env([0, 0, 1, 0], [at, 0.001, 0.05], [0, 0, -4])) * 0.15
			});
			Out.ar(\out.kr(0), Pan2.ar((slap * 0.7 + (thump * 0.4) + bub) * amp, pan));
		}).add;

		// a step on the gravel: a burst of small stones
		SynthDef(\mani_step, {
			var amp = \amp.kr(0.05), pan = \pan.kr(0);
			var env = EnvGen.ar(Env.perc(0.004, 0.08, 1, -4), doneAction: 2);
			var grit = BPF.ar(Dust.ar(900) * 2, 2600, 1.3) + (LPF.ar(WhiteNoise.ar(1), 500) * 0.4);
			Out.ar(\out.kr(0), Pan2.ar(grit * env * amp, pan));
		}).add;

		// the wheels turning: a low wooden rumble
		SynthDef(\mani_rumble, {
			var lvl = \level.kr(0).lag(0.4);
			var sig = (LPF.ar(BrownNoise.ar(1), 110) * 0.8) + (BPF.ar(PinkNoise.ar(1), 520, 2) * 0.05);
			Out.ar(\out.kr(0), Pan2.ar(sig * lvl, 0.15));
		}).add;

		// the stream: bubbles of every size, and the rush under them
		SynthDef(\mani_stream, {
			var flow = \flow.kr(0.5).lag(1.5), lvl = \level.kr(0.5).lag(0.3);
			var rate = (flow * 70) + 3;
			var bubbles = Mix.fill(6, { |i|
				var t = Dust.ar(rate / 6);
				var f = TExpRand.ar(350, 3200 - (flow * 1200), t);
				var d = (0.043 * f) + (0.0014 * (f ** 1.5));
				var env = Decay.ar(t, 6.9 / d);
				SinOsc.ar(f * (1 + (0.1 * d * Sweep.ar(t, 1)))) * env * TRand.ar(0.2, 1, t)
			});
			var rush = (BPF.ar(PinkNoise.ar([1, 1]), 650, 1.6) * 0.35) + (LPF.ar(BrownNoise.ar([1, 1]), 260) * 0.25);
			var sig = (bubbles * 0.09 * [1, 0.8]) + (rush * (0.25 + (flow * 0.75)));
			Out.ar(\out.kr(0), Balance2.ar(sig[0], sig[1], -0.75) * lvl * (0.3 + (flow * 0.7)));
		}).add;

		// the wind over the ridge, and the flags flapping in it
		SynthDef(\mani_wind, {
			var u = \u.kr(0.3).lag(0.4), lvl = \level.kr(0.5).lag(0.3);
			var wob = LFNoise2.kr([0.27, 0.31]);
			var howl = BPF.ar(PinkNoise.ar([1, 1]), (260 + (u * 700)) * (1 + (wob * 0.12)), 0.35 - (u * 0.15)) * 1.4;
			var hiss = HPF.ar(PinkNoise.ar([1, 1]), 2500) * 0.12;
			var ff = (2.5 + (u * 13)) * LFNoise1.kr([1.7, 2.1]).range(0.8, 1.25);
			var flap = BPF.ar(WhiteNoise.ar([1, 1]), 1100, 0.9) * LFPulse.kr(ff, 0, 0.25).lag(0.006) * 0.3;
			var sig = ((howl + hiss) * (u ** 1.5) * 2.5) + (flap * u.max(0.05) * 1.5);
			Out.ar(\out.kr(0), sig * lvl);
		}).add;

		// a dungchen: the lips buzz in a narrow pulse, the long tube shapes
		// it, and the low growl doubles the period now and then
		SynthDef(\mani_horn, {
			var gate = \gate.kr(0), freq = \freq.kr(57).lag(0.6), amp = \amp.kr(0.3).lag(1.2), growl = \growl.kr(0.3);
			var env = EnvGen.kr(Env.asr(2.2, 1, 3.0, [2, -3]), gate);
			var f = freq * LFNoise2.kr(5).range(0.996, 1.004) * (1 + LFNoise1.kr(0.2, 0.004));
			var lip = LFPulse.ar(f, 0, 0.16 + LFNoise2.kr(1.5, 0.04)) - 0.16;
			var sub = 1 + (SinOsc.ar(f * 0.5) * growl * LFNoise2.kr(0.7).range(0.2, 1));
			var src = lip * sub;
			var tube = Mix(BPF.ar(src, f * [2, 4, 7, 11], [0.12, 0.1, 0.08, 0.08], [1.4, 1, 0.6, 0.3])) + (LPF.ar(src, f * 3) * 0.7);
			var sig = LPF.ar(tube, 1600) * env * amp;
			DetectSilence.kr(A2K.kr(Amplitude.ar(sig, 0.05, 0.5)) + Trig1.kr(gate, 0.5), 0.0001, 1.0, doneAction: 1);
			Out.ar(\out.kr(0), Pan2.ar(sig, \pan.kr(0.6)));
		}).add;

		// the valley: what is near, what is far, and their echo off the slopes
		SynthDef(\mani_master, {
			var n = In.ar(\near.kr(0), 2), fa = In.ar(\far.kr(0), 2), space = \space.kr(0.35);
			var wet = FreeVerb2.ar((n[0] * space) + fa[0], (n[1] * space) + fa[1], 1, 0.88, 0.45);
			var sig = n + (fa * 0.45) + (wet * (0.5 + space));
			sig = Limiter.ar(LeakDC.ar(sig) * \level.kr(1), 0.95, 0.01);
			Out.ar(\out.kr(0), sig);
		}).add;

		s.sync;

		near = Bus.audio(s, 2);
		far = Bus.audio(s, 2);
		grp = Group.tail(context.xg);
		s.sync;
		bells = Array.fill(10, { |i| Synth.tail(grp, \mani_bell, [\out, near, \freq, 400 + (i * 80)]) });
		horns = Array.fill(2, { |i| Synth.tail(grp, \mani_horn, [\out, far, \pan, 0.55 + (i * 0.15)]) });
		stream = Synth.tail(grp, \mani_stream, [\out, near, \flow, 0.5, \level, 0]);
		wind = Synth.tail(grp, \mani_wind, [\out, near, \u, 0.3, \level, 0]);
		rumble = Synth.tail(grp, \mani_rumble, [\out, near]);
		master = Synth.tail(context.xg, \mani_master, [\near, near, \far, far, \out, context.out_b]);
		s.sync;
		bells.do({ |b| b.run(false) });
		horns.do({ |h| h.run(false) });

		this.addCommand("bell", "iffff", { arg msg;
			var b = bells[(msg[1].asInteger - 1).clip(0, 9)];
			b.set(\freq, msg[2], \ring, msg[3], \pan, msg[4], \split, msg[5]);
		});

		// the trigger before the wake-up, in one bundle, so a sleeping bell
		// cannot fall asleep again before it hears the stroke
		this.addCommand("strike", "iff", { arg msg;
			var b = bells[(msg[1].asInteger - 1).clip(0, 9)];
			s.makeBundle(nil, {
				b.set(\amp, msg[2], \hard, msg[3], \t_strike, 1);
				b.run(true);
			});
		});

		this.addCommand("splash", "ff", { arg msg;
			Synth.head(grp, \mani_splash, [\out, near, \amp, msg[1], \pan, msg[2]]);
		});

		this.addCommand("step", "ff", { arg msg;
			Synth.head(grp, \mani_step, [\out, near, \amp, msg[1], \pan, msg[2]]);
		});

		this.addCommand("rumble", "f", { arg msg; rumble.set(\level, msg[1]) });
		this.addCommand("stream", "ff", { arg msg; stream.set(\flow, msg[1], \level, msg[2]) });
		this.addCommand("wind", "ff", { arg msg; wind.set(\u, msg[1], \level, msg[2]) });

		this.addCommand("horn", "ifff", { arg msg;
			var h = horns[(msg[1].asInteger - 1).clip(0, 1)];
			if (msg[3] > 0) {
				s.makeBundle(nil, {
					h.set(\freq, msg[2], \amp, msg[3], \growl, msg[4], \gate, 1);
					h.run(true);
				});
			} {
				h.set(\gate, 0);
			};
		});

		this.addCommand("valley", "f", { arg msg; master.set(\space, msg[1]) });
		this.addCommand("level", "f", { arg msg; master.set(\level, msg[1]) });
	}

	free {
		if (master.notNil) { master.free; master = nil };
		if (grp.notNil) { grp.free; grp = nil };
		if (near.notNil) { near.free; near = nil };
		if (far.notNil) { far.free; far = nil };
	}
}
