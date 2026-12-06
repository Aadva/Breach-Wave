extends Node
## Autoload: placeholder sound effects, synthesized in code at startup (no audio files needed).
## Replace a sound later by putting a real AudioStream into `sounds[name]`.
## Usage: Sfx.play("death")

const RATE := 22050
const MIN_INTERVAL := 0.06   # same sound can't retrigger faster than this (tower spam)
const VOICES := 10

var sounds: Dictionary = {}       # name -> AudioStream
var volumes: Dictionary = {}      # name -> volume_db
var _last_played: Dictionary = {} # name -> time in seconds
var _players: Array[AudioStreamPlayer] = []
var _next_player: int = 0


func _ready() -> void:
    process_mode = Node.PROCESS_MODE_ALWAYS
    for i in VOICES:
        var p := AudioStreamPlayer.new()
        add_child(p)
        _players.append(p)

    _add("shot_gunner", _tone(0.07, 900.0, 500.0, 0.35, "square"), -14.0)
    _add("shot_cannon", _tone(0.25, 140.0, 50.0, 0.8, "noise_low"), -6.0)
    _add("shot_flak", _tone(0.05, 1400.0, 900.0, 0.4, "noise"), -16.0)
    _add("shot_frost", _tone(0.18, 1800.0, 2400.0, 0.0, "sine"), -14.0)
    _add("death", _tone(0.12, 500.0, 120.0, 0.2, "square"), -12.0)
    _add("base_hit", _tone(0.3, 110.0, 60.0, 0.5, "noise_low"), -4.0)
    _add("buy", _tone(0.06, 700.0, 1000.0, 0.0, "sine"), -12.0)
    _add("upgrade", _arpeggio([523.0, 659.0, 784.0], 0.07), -10.0)
    _add("spell", _tone(0.35, 300.0, 1200.0, 0.25, "noise"), -8.0)
    _add("combo", _arpeggio([784.0, 988.0], 0.06), -10.0)
    _add("send", _arpeggio([262.0, 330.0, 392.0], 0.1), -8.0)
    _add("reinforce", _arpeggio([392.0, 311.0, 262.0], 0.12), -8.0)
    _add("victory", _arpeggio([523.0, 659.0, 784.0, 1047.0], 0.16), -6.0)
    _add("defeat", _arpeggio([392.0, 330.0, 262.0, 196.0], 0.22), -6.0)


func play(sound_name: String) -> void:
    if not sounds.has(sound_name):
        return
    var now := Time.get_ticks_msec() / 1000.0
    if now - float(_last_played.get(sound_name, -10.0)) < MIN_INTERVAL:
        return
    _last_played[sound_name] = now
    var p := _players[_next_player]
    _next_player = (_next_player + 1) % _players.size()
    p.stream = sounds[sound_name]
    p.volume_db = volumes.get(sound_name, 0.0)
    p.play()


func _add(sound_name: String, stream: AudioStream, volume_db: float) -> void:
    sounds[sound_name] = stream
    volumes[sound_name] = volume_db


## A single tone sweeping from f0 to f1 with a fast attack and linear fade-out.
## kind: "sine", "square", "noise" (noise mixed with the tone), "noise_low" (rumbly noise).
func _tone(length: float, f0: float, f1: float, noise: float, kind: String) -> AudioStreamWAV:
    var n := int(length * RATE)
    var data := PackedByteArray()
    data.resize(n * 2)
    var rng := RandomNumberGenerator.new()
    rng.seed = hash(kind) + int(f0)
    var phase := 0.0
    var low := 0.0
    for i in n:
        var t := float(i) / n
        var f := lerpf(f0, f1, t)
        phase += TAU * f / RATE
        var s := sin(phase)
        if kind == "square":
            s = 1.0 if s >= 0.0 else -1.0
        var r := rng.randf_range(-1.0, 1.0)
        low = lerpf(low, r, 0.08)   # low-passed noise
        match kind:
            "noise":
                s = lerpf(s, r, noise)
            "noise_low":
                s = lerpf(s, low * 3.0, noise)
        var env := minf(1.0, t * 40.0) * (1.0 - t)
        data.encode_s16(i * 2, int(clampf(s * env, -1.0, 1.0) * 30000.0))
    return _wav(data)


func _arpeggio(freqs: Array, note_len: float) -> AudioStreamWAV:
    var data := PackedByteArray()
    for f in freqs:
        var note := _tone(note_len, f, f, 0.0, "sine")
        data.append_array(note.data)
    return _wav(data)


func _wav(data: PackedByteArray) -> AudioStreamWAV:
    var w := AudioStreamWAV.new()
    w.format = AudioStreamWAV.FORMAT_16_BITS
    w.mix_rate = RATE
    w.stereo = false
    w.data = data
    return w
