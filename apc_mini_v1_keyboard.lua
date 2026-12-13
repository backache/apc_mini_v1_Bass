-- APC Mini V1 four-octave bass performance controller.
--
-- Inputs:
--   Pads 0-63: keyboard
--   Buttons 64-71: bass sound selection
--   Buttons 82-89: performance modes
--   Faders CC 48-56: tone and performance controls
--
-- Outputs:
--   APC MINI: LED feedback
--   Microsoft GS Wavetable Synth: bass sound

local APC_PORT_MATCH = "APC MINI"
local SYNTH_PORT_MATCH = "Microsoft GS Wavetable Synth"

local PAD_LED_OFF = 0
local PAD_LED_GREEN = 1
local PAD_LED_RED = 3
local BUTTON_LED_OFF = 0
local BUTTON_LED_ON = 1

local MUTED_LENGTH_MS = 190

local NOTE_MAP = {
    [0] = 24, 26, 28, 29, 31, 33, 35, 36,
    25, 27, 28, 30, 32, 34, 35, 37,
    36, 38, 40, 41, 43, 45, 47, 48,
    37, 39, 40, 42, 44, 46, 47, 49,
    48, 50, 52, 53, 55, 57, 59, 60,
    49, 51, 52, 54, 56, 58, 59, 61,
    60, 62, 64, 65, 67, 69, 71, 72,
    61, 63, 64, 66, 68, 70, 71, 73,
}

local BLACK_PITCH_CLASS = {
    [1] = true,  -- C#
    [3] = true,  -- D#
    [6] = true,  -- F#
    [8] = true,  -- G#
    [10] = true, -- A#
}

-- Program-change values are zero-based.
local BASS_PROGRAMS = {
    [64] = 32, -- Acoustic Bass
    [65] = 33, -- Electric Bass (finger)
    [66] = 34, -- Electric Bass (pick)
    [67] = 35, -- Fretless Bass
    [68] = 36, -- Slap Bass 1
    [69] = 37, -- Slap Bass 2
    [70] = 38, -- Synth Bass 1
    [71] = 39, -- Synth Bass 2
}

local BASS_NAMES = {
    [32] = "Acoustic Bass",
    [33] = "Electric Bass (finger)",
    [34] = "Electric Bass (pick)",
    [35] = "Fretless Bass",
    [36] = "Slap Bass 1",
    [37] = "Slap Bass 2",
    [38] = "Synth Bass 1",
    [39] = "Synth Bass 2",
}

local FADER_TARGETS = {
    [48] = 11, -- Expression
    [49] = 74, -- Brightness
    [50] = 73, -- Attack
    [51] = 72, -- Release
    [52] = 91, -- Reverb
    [53] = 93, -- Chorus
    [54] = 5,  -- Portamento time
    -- CC 55 controls velocity internally.
    [56] = 7,  -- Master volume
}

local apcIn
local apcOut
local synthOut

local currentProgram = 33
local octaveOffset = 0
local sustainEnabled = false
local glideEnabled = false
local mutedEnabled = false
local accentEnabled = false
local velocityScale = 100

-- Pad number -> sounding output note.
local activeNotes = {}

-- Output note -> number of pads currently holding it.
-- This prevents repeated E/B/C pads from cutting each other off.
local noteCounts = {}

-- Pad number -> automatic Note Off time.
local mutedDeadlines = {}

local function clamp(value, minimum, maximum)
    if value < minimum then
        return minimum
    end

    if value > maximum then
        return maximum
    end

    return value
end

local function findPort(ports, partialName)
    local wanted = string.lower(partialName)

    for index, name in pairs(ports) do
        if string.find(string.lower(name), wanted, 1, true) then
            return index, name
        end
    end

    return nil, nil
end

local function showPorts(label, ports)
    print(label .. ":")

    for index, name in pairs(ports) do
        midiox.printf("  %d: %s", index, name)
    end
end

local function sendSynth(status, data1, data2)
    if synthOut then
        midiox.sendMidi(synthOut, status, data1, data2)
    end
end

local function sendCC(controller, value)
    sendSynth(
        midiox.setChannel(midiox.CC, 1),
        controller,
        clamp(value, 0, 127)
    )
end

local function sendProgram(program)
    sendSynth(
        midiox.setChannel(midiox.PROGRAM_CHANGE, 1),
        program,
        0
    )
end

local function setLED(note, value)
    if apcOut then
        midiox.sendMidi(
            apcOut,
            midiox.setChannel(midiox.NOTE_ON, 1),
            note,
            value
        )
    end
end

local function lightKeyboard()
    for pad = 0, 63 do
        local outputNote = NOTE_MAP[pad]
        local pitchClass = outputNote % 12

        if BLACK_PITCH_CLASS[pitchClass] then
            setLED(pad, PAD_LED_RED)
        else
            setLED(pad, PAD_LED_GREEN)
        end
    end
end

local function updateProgramLEDs()
    for note = 64, 71 do
        setLED(note, BUTTON_LED_OFF)
    end

    local selectedButton = 64 + (currentProgram - 32)
    setLED(selectedButton, BUTTON_LED_ON)
end

local function updateModeLEDs()
    for note = 82, 89 do
        setLED(note, BUTTON_LED_OFF)
    end

    if octaveOffset == -12 then
        setLED(82, BUTTON_LED_ON)
    elseif octaveOffset == 0 then
        setLED(83, BUTTON_LED_ON)
    elseif octaveOffset == 12 then
        setLED(84, BUTTON_LED_ON)
    end

    if sustainEnabled then
        setLED(85, BUTTON_LED_ON)
    end

    if glideEnabled then
        setLED(86, BUTTON_LED_ON)
    end

    if mutedEnabled then
        setLED(87, BUTTON_LED_ON)
    end

    if accentEnabled then
        setLED(88, BUTTON_LED_ON)
    end
end

local function clearAllLEDs()
    for pad = 0, 63 do
        setLED(pad, PAD_LED_OFF)
    end

    for note = 64, 71 do
        setLED(note, BUTTON_LED_OFF)
    end

    for note = 82, 89 do
        setLED(note, BUTTON_LED_OFF)
    end
end

local function panicAllNotes()
    sendCC(64, 0)  -- Sustain off
    sendCC(123, 0) -- All Notes Off
    sendCC(120, 0) -- All Sound Off

    activeNotes = {}
    noteCounts = {}
    mutedDeadlines = {}
end

local function releasePad(pad, releaseVelocity)
    local outputNote = activeNotes[pad]

    if not outputNote then
        return
    end

    activeNotes[pad] = nil
    mutedDeadlines[pad] = nil

    local count = (noteCounts[outputNote] or 1) - 1

    if count <= 0 then
        noteCounts[outputNote] = nil

        sendSynth(
            midiox.setChannel(midiox.NOTE_OFF, 1),
            outputNote,
            clamp(releaseVelocity or 0, 0, 127)
        )
    else
        noteCounts[outputNote] = count
    end
end

local function pressPad(pad, inputVelocity)
    -- Clear any stale state for this physical pad.
    if activeNotes[pad] then
        releasePad(pad, 0)
    end

    local outputNote = NOTE_MAP[pad] + octaveOffset
    outputNote = clamp(outputNote, 0, 127)

    local velocity =
        math.floor((inputVelocity * velocityScale / 127) + 0.5)

    if accentEnabled then
        velocity = velocity + 25
    end

    velocity = clamp(velocity, 1, 127)

    local count = noteCounts[outputNote] or 0

    activeNotes[pad] = outputNote
    noteCounts[outputNote] = count + 1

    -- Only start the note once if two duplicate pads are held.
    if count == 0 then
        sendSynth(
            midiox.setChannel(midiox.NOTE_ON, 1),
            outputNote,
            velocity
        )
    end

    if mutedEnabled then
        mutedDeadlines[pad] =
            midiox.getTimeMs() + MUTED_LENGTH_MS
    end
end

local function selectProgram(program)
    panicAllNotes()
    currentProgram = program
    sendProgram(currentProgram)
    updateProgramLEDs()

    midiox.printf(
        "Bass sound: %s (program %d)",
        BASS_NAMES[currentProgram],
        currentProgram
    )
end

local function selectOctave(offset)
    panicAllNotes()
    octaveOffset = offset
    updateModeLEDs()

    if offset < 0 then
        print("Octave: down")
    elseif offset > 0 then
        print("Octave: up")
    else
        print("Octave: normal")
    end
end

local function toggleSustain()
    sustainEnabled = not sustainEnabled

    -- Sustain and muted mode are mutually exclusive.
    if sustainEnabled and mutedEnabled then
        mutedEnabled = false
    end

    sendCC(64, sustainEnabled and 127 or 0)
    updateModeLEDs()

    print("Sustain: " .. (sustainEnabled and "on" or "off"))
end

local function toggleGlide()
    glideEnabled = not glideEnabled
    sendCC(65, glideEnabled and 127 or 0)
    updateModeLEDs()

    print("Glide: " .. (glideEnabled and "on" or "off"))
end

local function toggleMuted()
    mutedEnabled = not mutedEnabled

    -- Muted mode cannot work while the sustain pedal is held.
    if mutedEnabled and sustainEnabled then
        sustainEnabled = false
        sendCC(64, 0)
    end

    updateModeLEDs()

    print("Muted mode: " .. (mutedEnabled and "on" or "off"))
end

local function toggleAccent()
    accentEnabled = not accentEnabled
    updateModeLEDs()

    print("Accent: " .. (accentEnabled and "on" or "off"))
end

function onStart()
    local inputs = midiox.getInPorts()
    local outputs = midiox.getOutPorts()

    local apcInName
    local apcOutName
    local synthOutName

    apcIn, apcInName = findPort(inputs, APC_PORT_MATCH)
    apcOut, apcOutName = findPort(outputs, APC_PORT_MATCH)
    synthOut, synthOutName =
        findPort(outputs, SYNTH_PORT_MATCH)

    showPorts("Open MIDI inputs", inputs)
    showPorts("Open MIDI outputs", outputs)

    if apcIn then
        midiox.printf(
            "APC input: %d - %s",
            apcIn,
            apcInName
        )
    else
        print("ERROR: APC Mini input was not found.")
    end

    if apcOut then
        midiox.printf(
            "APC LED output: %d - %s",
            apcOut,
            apcOutName
        )
    else
        print("ERROR: APC Mini output was not found.")
    end

    if synthOut then
        midiox.printf(
            "Bass synth output: %d - %s",
            synthOut,
            synthOutName
        )
    else
        print("ERROR: Microsoft GS Wavetable Synth was not found.")
    end

    panicAllNotes()
    sendProgram(currentProgram)
    sendCC(65, 0)

    clearAllLEDs()
    lightKeyboard()
    updateProgramLEDs()
    updateModeLEDs()

    midiox.setTimer(10)

    midiox.printf(
        "Ready: %s",
        BASS_NAMES[currentProgram]
    )
end

function onStop()
    midiox.setTimer(0)
    panicAllNotes()
    clearAllLEDs()

    print("APC bass controller stopped.")
end

function onTimer()
    local now = midiox.getTimeMs()
    local expiredPads = {}

    -- Collect first so the table is not modified during iteration.
    for pad, deadline in pairs(mutedDeadlines) do
        if now >= deadline then
            expiredPads[#expiredPads + 1] = pad
        end
    end

    for _, pad in ipairs(expiredPads) do
        releasePad(pad, 0)
    end
end

function onMidi(inPort, status, data1, data2)
    if not apcIn or inPort ~= apcIn then
        return true
    end

    local msgType = midiox.getMsgType(status)
    local isNoteOn =
        msgType == midiox.NOTE_ON and data2 > 0
    local isNoteOff =
        msgType == midiox.NOTE_OFF
        or (msgType == midiox.NOTE_ON and data2 == 0)

    -- Main 8x8 keyboard.
    if data1 >= 0 and data1 <= 63
        and (isNoteOn or isNoteOff) then

        if isNoteOn then
            pressPad(data1, data2)
        else
            releasePad(data1, data2)
        end

        return false
    end

    -- Bass sound buttons, notes 64-71.
    if BASS_PROGRAMS[data1]
        and (isNoteOn or isNoteOff) then

        if isNoteOn then
            selectProgram(BASS_PROGRAMS[data1])
        end

        return false
    end

    -- Performance buttons, notes 82-89.
    if data1 >= 82 and data1 <= 89
        and (isNoteOn or isNoteOff) then

        if isNoteOn then
            if data1 == 82 then
                selectOctave(-12)
            elseif data1 == 83 then
                selectOctave(0)
            elseif data1 == 84 then
                selectOctave(12)
            elseif data1 == 85 then
                toggleSustain()
            elseif data1 == 86 then
                toggleGlide()
            elseif data1 == 87 then
                toggleMuted()
            elseif data1 == 88 then
                toggleAccent()
            elseif data1 == 89 then
                setLED(89, BUTTON_LED_ON)
                panicAllNotes()
                print("Panic: all notes off")
            end
        elseif data1 == 89 then
            setLED(89, BUTTON_LED_OFF)
        end

        return false
    end

    -- Faders CC 48-56.
    if msgType == midiox.CC
        and data1 >= 48 and data1 <= 56 then

        if data1 == 55 then
            velocityScale = data2
        else
            local targetCC = FADER_TARGETS[data1]

            if targetCC then
                sendCC(targetCC, data2)
            end
        end

        return false
    end

    -- Swallow unused APC controls so they do not play stray notes.
    return false
end