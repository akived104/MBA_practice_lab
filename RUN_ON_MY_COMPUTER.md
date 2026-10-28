# Running MBA Practice Lab on your computer

Commands are given for **Mac** (Terminal app) and **Windows** (PowerShell).
Start by unzipping `MBA_Practice_Lab.zip`. You get a folder
`MBA_Practice_Lab` with `web_build`, `source` and `screenshots` inside.

## Option A: quick start, in your browser (about 2 minutes)

The `web_build` folder is the finished app. Browsers won't run it if you
double-click `index.html`, so you start a small local web server instead.

1. Open Terminal (Mac) or PowerShell (Windows) and go into the folder:

   ```bash
   cd ~/Downloads/MBA_Practice_Lab/web_build        # Mac
   cd $HOME\Downloads\MBA_Practice_Lab\web_build    # Windows
   ```

   (Change the path if you unzipped somewhere else.)

2. Start the server with whichever of these works on your machine:

   ```bash
   python3 -m http.server 8080      # Mac (Python comes with macOS developer tools)
   py -m http.server 8080           # Windows, if Python is installed
   npx serve -l 8080                # Mac or Windows, if Node.js is installed
   ```

   If neither Python nor Node is installed, install Python from
   [python.org/downloads](https://www.python.org/downloads/) and try again.

3. Open **http://localhost:8080** in Chrome, Edge or Safari, and create an
   account.

Leave the Terminal window open while you use the app. Press `Ctrl+C` to
stop it. Your accounts and progress are saved in that browser, so use
**Progress → Create backup** if you want to move them.

## Option B: full source with Flutter (phone, desktop app, or to change the code)

1. Install Flutter by following
   [docs.flutter.dev/get-started/install](https://docs.flutter.dev/get-started/install)
   for your OS. Then run `flutter doctor` and fix anything it marks in red
   that relates to the platform you want.
2. Go into the source and fetch the packages:

   ```bash
   cd ~/Downloads/MBA_Practice_Lab/source
   flutter pub get
   ```

3. Run it:

   ```bash
   flutter run -d chrome     # in Chrome
   flutter run -d macos      # Mac desktop app (needs Xcode)
   flutter run -d windows    # Windows desktop app (needs Visual Studio with "Desktop development with C++")
   flutter devices           # lists connected phones or emulators; then flutter run -d <id>
   ```

   If an Android or iOS build complains about missing project files, run
   `flutter create --platforms=android,ios .` once inside `source`, and
   then try again.

4. Optional: run the tests with `flutter test`.

## Option C: turn on the AI case coach on your computer

The AI coach needs the coach server running, plus an Anthropic API key from
[console.anthropic.com](https://console.anthropic.com) (under **API keys**,
with some credit added). Without it, the app uses the offline coach.

1. Install Node.js 20 or later from [nodejs.org](https://nodejs.org).
2. In a **second** Terminal or PowerShell window:

   ```bash
   cd ~/Downloads/MBA_Practice_Lab/source/coach_server
   npm install
   ```

3. Set your key and start the server:

   ```bash
   export ANTHROPIC_API_KEY="sk-ant-..."     # Mac
   npm start
   ```

   ```powershell
   $env:ANTHROPIC_API_KEY="sk-ant-..."       # Windows
   npm start
   ```

   You should see `Coach server listening on port 8787`.

4. In the app, open **Settings → AI case coach**, enter
   `http://localhost:8787`, then choose **Test connection** and **Save**.
5. Finish a simulation and choose **Debrief my decisions** or **Mock
   interview on this case**.

The server only runs while that window is open. To give the AI coach to
students, deploy it online instead (see `coach_server/README.md`).
