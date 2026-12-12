# Audio credits and licenses

Weapon fire, reload, bat, and chainsaw assets in `audio/sfx/` are **edited
excerpts** of openly licensed field recordings (not synthesized beeps). Each
file was trimmed to a single one-shot (or a short mechanical phrase), mixed to
mono, high-passed, peak-normalized to **−1.0 dBFS** (absolute peak sample
&lt; 0.90), faded, and written as 44.1 kHz 16-bit PCM. Rapid-fire guns keep a
short tail so MP5 / assault-rifle polyphony stays under the **Weapons** bus
compressor + limiter.

Re-master from the raw library with `WEAPON_SFX_SRC=/path python3 tools/master_weapon_audio.py`.
`tools/gen_audio.py` will **not** overwrite these recorded files.

## Firearm library (fire + reload)

**The Free Firearm Sound Library** (“Prepared SFX” gunshots + “Master Tracks”
handling), recorded by Ben Jaszczak, Brian Nelson, Kevin Heras, and Matthew
Nanney. Posted on [OpenGameArt](https://opengameart.org/content/the-free-firearm-sound-library)
by bart. **CC0 1.0** (public-domain dedication, “CC0 NO RIGHTS RESERVED”).

Mirror used: [buddingmonkey/FreeFirearmsSFXLibrary](https://github.com/buddingmonkey/FreeFirearmsSFXLibrary).

| Game weapon | Role | Recorded firearm / take | Source files |
| --- | --- | --- | --- |
| `pistol` | 9mm semi-auto crack | Walther PPQ, 9×19mm, near stereo | `Prepared SFX/Walther PPQ/X_39P.wav` |
| `pistol` | magazine reload | PPQ detach mag + insert loaded mag + full cycle | `Master Tracks/Walther PPQ/X_5.wav`, `X_4.wav`, `X_23.wav` |
| `revolver` | heavier magnum-class bark | Smith & Wesson 642 .38 Special revolver, pitched −2.5 st and low-shelved; low-end layer from 1911 .45 ACP | `Prepared SFX/Smith & Wesson 642/V_27P.wav`, `Prepared SFX/1911/A_42P.wav` |
| `revolver` | cylinder reload | open cylinder + insert shells + close cylinder | `Master Tracks/Smith & Wesson 642/V_0.wav`, `V_2.wav`, `V_1.wav` |
| `shotgun` | 12-gauge blast | Benelli Nova pump 12 ga, with a Winchester Model 12 body layer | `Prepared SFX/Nova/O_21P.wav`, `Prepared SFX/Model 12/K_22P.wav` |
| `shotgun` | pump / shell rack | Nova load mag + full cycle loaded | `Master Tracks/Nova/O_3.wav`, `O_6.wav` |
| `assault_rifle` | 5.56mm crack (short tail) | AR-15 / M4, 5.56×45, near stereo | `Prepared SFX/AR-15/D_32P.wav` |
| `assault_rifle` | mag reload | detach + insert loaded mag + full rack | `Master Tracks/AR-15/D_5.wav`, `D_4.wav`, `D_14.wav` |
| `hunting_rifle` | .30-06 boom | Tikka T3 .30-06, with Springfield 1917 .30-06 body | `Prepared SFX/Tikka/W_29P.wav`, `Prepared SFX/1917/B_24P.wav` |
| `hunting_rifle` | bolt cycle | insert loaded mag + full bolt cycle | `Master Tracks/Tikka/W_4.wav`, `W_16.wav` |
| `mp5` | tight 9mm SMG pop | Carl Gustav M45 / Swedish K, 9mm SMG (same class as MP5) | `Prepared SFX/Carl Gustav M45/G_31P.wav` |
| `mp5` | mag reload | detach mag + insert mag + lock bolt | `Master Tracks/Carl Gustav M45_Swedish K/G_9.wav`, `G_8.wav`, `G_2.wav` |
| `m14` | punchy 7.62 semi-auto bark | Tikka T3 / Springfield 1917 .30-06 body, shortened and low-shelved for a battle-rifle crack (same class as 7.62 NATO) | `Prepared SFX/Tikka/W_29P.wav`, `Prepared SFX/1917/B_24P.wav` (derived in-repo from `gun_rifle.wav`) |
| `m14` | box-magazine reload | AR-15 mag cycle (steel box mag, same handling class as an M14 20-round) | `Master Tracks/AR-15/D_5.wav`, `D_4.wav`, `D_14.wav` (derived in-repo from `reload_ar.wav`) |
| generic `reload.wav` | fallback | same as pistol magazine reload | (copy of pistol reload master) |

## Baseball bat

| Asset | Recording | License |
| --- | --- | --- |
| `bat_swing.wav` | Wooden stick swish from [Swishes Sound Pack](https://opengameart.org/content/swishes-sound-pack) by artisticdude (`swish-9.wav`), layered with a wood impact from [Wood and Metal Sound Effects: Volume 2](https://opengameart.org/content/wood-and-metal-sound-effects-volume-2) by Ogrebane (`wood8.aif`) | **CC0** |

The swishes were recorded by swinging sticks of wood in front of a camcorder mic.

## Chainsaw

| Asset | Recording | License |
| --- | --- | --- |
| `chainsaw_buzz.wav` | Loop cut from [Chainsaw 3.ogg](https://commons.wikimedia.org/wiki/File:Chainsaw_3.ogg) and [Chainsaw 6.ogg](https://commons.wikimedia.org/wiki/File:Chainsaw_6.ogg) by ezwa, originally from pdsounds.org (PDSounds 650 / 653), transferred to Wikimedia Commons by Fæ | **Public domain** |

## Mix notes

- Music bus default **−6 dB**; SFX bus **0 dB**; Weapons bus **−2.5 dB** sending into SFX so the SFX slider still owns guns.
- Weapons bus: compressor (−12 dB, 5:1) then limiter (ceiling **−1.0 dBFS**). Master bus limiter ceiling **−0.3 dBFS**.
- MP5 / AR one-shots are shorter and sit several dB quieter so a 12-voice poly pool does not clip on full-auto.
- Other world SFX (groans, hits, breach, ambience) remain the procedural set from `tools/gen_audio.py`.
