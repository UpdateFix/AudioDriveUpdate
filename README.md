# Google Meet Audio → Drive Updater

Automated tool that captures, processes, and uploads Google Meet audio recordings to Google Drive.

## Features

- Detects new Google Meet recordings
- Extracts and optimizes audio tracks
- Uploads files to a designated Google Drive folder
- Organizes recordings by date / meeting name
- Optional transcription and summary generation
- Notification support (email / Slack / webhook)

## Requirements

- Python 3.10+
- Google Cloud project with:
  - Google Drive API enabled
  - Google Meet API (or Calendar + Drive access) enabled
- OAuth 2.0 credentials (`credentials.json`)
- FFmpeg (for audio processing)

## Installation

```bash
git clone <your-repo-url>
cd google-meet-audio-drive-updater
python -m venv venv
source venv/bin/activate   # Windows: venv\Scripts\activate
pip install -r requirements.txt
```

## Configuration

1. Place your Google OAuth credentials file as `credentials.json` in the project root.
2. Copy the example environment file and edit it:

```bash
cp .env.example .env
```

Example `.env`:

```env
GOOGLE_DRIVE_FOLDER_ID=your_folder_id_here
MEET_RECORDINGS_SOURCE=drive   # or local path
AUDIO_FORMAT=mp3
AUDIO_BITRATE=128k
ENABLE_TRANSCRIPTION=false
NOTIFICATION_WEBHOOK=
```

## Usage

### One-time run

```bash
python main.py --once
```

### Continuous watcher (recommended)

```bash
python main.py --watch
```

### Process a specific file

```bash
python main.py --file /path/to/recording.mp4
```

## Project Structure

```
.
├── main.py                 # Entry point
├── config.py               # Configuration loader
├── auth/
│   └── google_auth.py      # OAuth & token handling
├── processors/
│   ├── audio_extractor.py  # Extract & convert audio with FFmpeg
│   └── uploader.py         # Google Drive upload logic
├── utils/
│   └── naming.py           # Smart file naming / date organization
├── credentials.json        # (git-ignored)
├── token.json              # (git-ignored)
├── .env
├── requirements.txt
└── README.md
```

## Google Cloud Setup (Quick)

1. Go to [Google Cloud Console](https://console.cloud.google.com/)
2. Create a project (or select existing)
3. Enable **Google Drive API**
4. Configure OAuth consent screen
5. Create OAuth 2.0 Client ID (Desktop app)
6. Download the JSON and save as `credentials.json`

## Security Notes

- Never commit `credentials.json` or `token.json`
- Restrict the Drive folder permissions
- Use a service account if running unattended in production
- Rotate credentials periodically

## License

MIT
