# Media credits

## Pictures

`images/**` (and `app/assets/ui/*.png`) are from **Fluent Emoji** by Microsoft,
https://github.com/microsoft/fluentui-emoji. MIT License:

> Copyright (c) Microsoft Corporation.
>
> Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:
>
> The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.
>
> THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.

To replace a picture, save a new PNG at the same path. Square, transparent background, at least 256 px.

## Voice

`audio/**` clips are **generated** with Piper TTS (https://github.com/rhasspy/piper, MIT),
voice `en_GB-cori-high` (trained on public-domain LibriVox recordings), by
`tools/generate_voice.py`. They are placeholders for real recordings: a recording
saved at the same path replaces the generated clip. `python tools/audio_script.py content`
lists every clip and its words.

## Font

`app/assets/fonts/Baloo2-Variable.ttf`: Baloo 2 by Ek Type, SIL Open Font License 1.1
(see `app/assets/fonts/Baloo2-OFL.txt`).
