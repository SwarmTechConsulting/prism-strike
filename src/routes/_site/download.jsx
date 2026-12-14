import { useEffect, useState } from "react";
import { createFileRoute, Link } from "@tanstack/react-router";
import { z } from "zod";
import { getLatestRelease } from "@/lib/server-fns";
import { fmtDate } from "@/components/hub/format";
import { GAME_FOCUS } from "@/components/hub/HubChrome";
import { Callout, Code, Eyebrow, GameButton, GameHeading, GameSection, Kbd, Panel, Steps } from "@/components/hub/game";
import { PLATFORMS, REPO, platformOf, usePlatform } from "@/components/hub/platforms";

export const Route = createFileRoute("/_site/download")({
  staticData: { tone: "game" },
  validateSearch: z.object({ os: z.enum(["windows", "macos", "linux"]).optional().catch(undefined) }),
  head: () => ({
    meta: [
      { title: "Download · Prism Strike" },
      { name: "description", content: "Download Prism Strike for Windows, macOS or Linux, with step-by-step install instructions." },
    ],
  }),
  loader: () => getLatestRelease(),
  headers: () => ({ "Cache-Control": "public, s-maxage=300" }),
  component: DownloadPage,
});

const fmtSize = (bytes) => (bytes ? `${Math.max(1, Math.round(bytes / 1024 / 1024))} MB` : "");

function DownloadPage() {
  const data = Route.useLoaderData();
  const { os: pinned } = Route.useSearch();
  const detected = usePlatform();
  const [tab, setTab] = useState(pinned || null);
  useEffect(() => {
    if (!tab && detected && detected !== "mobile") setTab(detected);
  }, [detected, tab]);
  const current = platformOf(tab || "windows");

  const release = data?.release || null;
  const pending = data?.pending || null;
  const assets = new Map((release?.assets || []).map((a) => [a.name, a]));
  const fileFor = (p) => assets.get(p.file) || null;

  return (
    <>
      <section className="relative isolate overflow-hidden border-b border-white/10">
        <img src="/media/shot-escort.jpg" alt="" className="absolute inset-0 -z-20 h-full w-full object-cover opacity-50" />
        <div className="absolute inset-0 -z-10 bg-[linear-gradient(90deg,#0b0718_0%,rgba(11,7,24,.85)_45%,rgba(11,7,24,.5)_100%),linear-gradient(0deg,#0b0718,transparent_50%)]" />
        <div className="mx-auto grid max-w-[1320px] gap-10 px-5 py-14 sm:px-10 lg:grid-cols-[1fr_460px] lg:py-20">
          <div className="title-rise">
            <Eyebrow>Free · PC alpha</Eyebrow>
            <h1 className="mt-4 font-game text-[46px] font-extrabold uppercase leading-[0.95] sm:text-[72px]">
              Download
              <br />
              <span className="text-[#a78bfa]">Prism Strike</span>
            </h1>
            <p className="mt-5 max-w-[540px] text-[18px] leading-[1.6] text-white/75">
              The game is a single zip file for your computer. There is no installer and no launcher: download it, unzip
              it, and open the game. The steps for your system are below, including the one-time security prompt.
            </p>
            {release && (
              <p className="mt-4 font-game text-[14px] font-semibold uppercase tracking-[0.12em] text-white/50">
                {release.name || release.tag} · released {fmtDate(release.published_at)} ·{" "}
                <a href={release.url} className={`text-[#67e8f9] hover:text-white ${GAME_FOCUS}`}>
                  What's new
                </a>
              </p>
            )}
          </div>

          <Panel className="title-rise self-center p-6" style={{ animationDelay: "120ms" }}>
            {release ? (
              <ReadyCard release={release} platform={current} asset={fileFor(current)} detected={detected} onPick={setTab} fileFor={fileFor} />
            ) : (
              <NotReady pending={pending} />
            )}
            {release && pending && (
              <p className="mt-4 border-t border-white/10 pt-4 text-[14px] text-white/55">
                {pending.name || pending.tag} is being built and will replace this download in about 15 minutes.
              </p>
            )}
          </Panel>
        </div>
      </section>

      <GameSection id="install">
        <GameHeading eyebrow="Step by step" title="Install and run">
          Choose your system. Each step says exactly what you will see the first time.
        </GameHeading>

        <div role="tablist" aria-label="Your system" className="mt-8 flex flex-wrap gap-3">
          {PLATFORMS.map((p) => (
            <button
              key={p.id}
              type="button"
              role="tab"
              aria-selected={current.id === p.id}
              onClick={() => setTab(p.id)}
              className={`game-skew px-7 py-3 font-game text-[16px] font-bold uppercase tracking-[0.1em] transition-colors ${GAME_FOCUS} ${
                current.id === p.id ? "bg-[#67e8f9] text-[#0b0718]" : "bg-white/[.06] text-white/70 hover:bg-white/15 hover:text-white"
              }`}
            >
              {p.name}
              {detected === p.id && <span className="ml-2 text-[11px] opacity-70">your PC</span>}
            </button>
          ))}
        </div>

        <div role="tabpanel" className="mt-8 grid gap-8 lg:grid-cols-[1fr_360px]">
          <Panel className="p-6 sm:p-8">
            <Steps steps={INSTALL[current.id](fileFor(current), release)} />
          </Panel>
          <div className="space-y-4">
            <Panel className="p-6">
              <b className="font-game text-[15px] font-bold uppercase tracking-[0.1em] text-[#67e8f9]">You need</b>
              <ul className="mt-3 space-y-2 text-[16px] text-white/70">
                <li>{current.needs}</li>
                <li>A graphics card from the last ten years or so</li>
                <li>About 300 MB of free space</li>
                <li>Internet for online play and your career (bots work offline)</li>
              </ul>
            </Panel>
            <Callout title="Why the security prompt?">
              The alpha builds are not code-signed yet, so {current.id === "macos" ? "macOS" : current.id === "windows" ? "Windows" : "your system"} doesn't
              recognise the publisher. The builds come straight from the{" "}
              <a href={`${REPO}/actions/workflows/godot.yml`} className="underline underline-offset-4 hover:text-white">
                public build pipeline
              </a>{" "}
              of the open source repository. You only confirm once.
            </Callout>
            <Panel className="p-6">
              <b className="font-game text-[15px] font-bold uppercase tracking-[0.1em] text-[#67e8f9]">Next</b>
              <p className="mt-2 text-[16px] leading-[1.55] text-white/70">
                The game is running. The guide covers controls, linking your account and playing with friends.
              </p>
              <GameButton to="/guide" className="mt-4">
                How to play ›
              </GameButton>
            </Panel>
          </div>
        </div>
      </GameSection>

      <GameSection className="!pt-0">
        <div className="grid gap-8 lg:grid-cols-[1fr_1fr]">
          <div>
            <GameHeading eyebrow="If something goes wrong" title="Troubleshooting" />
            <div className="mt-6 space-y-3">
              {TROUBLE.map(([q, a]) => (
                <details key={q} className="group game-panel rounded-[4px] px-5 py-4">
                  <summary className={`dusk-marker-none flex cursor-pointer list-none items-center justify-between gap-4 font-game text-[17px] font-bold ${GAME_FOCUS}`}>
                    {q}
                    <span className="text-[#67e8f9] transition-transform group-open:rotate-90">›</span>
                  </summary>
                  <div className="mt-3 space-y-2 text-[16px] leading-[1.6] text-white/70">{a}</div>
                </details>
              ))}
            </div>
          </div>
          <div>
            <GameHeading eyebrow="New version out?" title="Updating" />
            <Panel className="mt-6 p-6">
              <Steps
                steps={[
                  ["Download the new zip", "This page always offers the newest build. The title screen shows your version in the corner."],
                  ["Replace the old copy", "Delete the old PrismStrike folder (or app on a Mac) and unzip the new one in its place."],
                  [
                    "That's it",
                    "Your settings, your linked account and any match results still waiting to upload live in a separate folder, so they carry over.",
                  ],
                ]}
              />
            </Panel>
            <Panel className="mt-4 p-6">
              <b className="font-game text-[15px] font-bold uppercase tracking-[0.1em] text-[#67e8f9]">Uninstalling</b>
              <p className="mt-2 text-[16px] leading-[1.6] text-white/70">
                Delete the game folder (or PrismStrike.app). To also remove settings and the account link, delete:
              </p>
              <ul className="mt-3 space-y-2 text-[15px] text-white/70">
                <li>
                  Windows: <Code>%APPDATA%\Godot\app_userdata\PrismStrike</Code>
                </li>
                <li>
                  macOS: <Code>~/Library/Application Support/Godot/app_userdata/PrismStrike</Code>
                </li>
                <li>
                  Linux: <Code>~/.local/share/godot/app_userdata/PrismStrike</Code>
                </li>
              </ul>
            </Panel>
          </div>
        </div>
      </GameSection>
    </>
  );
}

function ReadyCard({ release, platform, asset, detected, onPick, fileFor }) {
  const others = PLATFORMS.filter((p) => p.id !== platform.id);
  return (
    <>
      <span className="font-game text-[13px] font-semibold uppercase tracking-[0.16em] text-white/55">
        {detected === "mobile" ? "Prism Strike is a PC game" : detected === platform.id ? "Detected your system" : "Selected system"}
      </span>
      <b className="mt-1 block font-game text-[34px] font-extrabold uppercase leading-none">{platform.name}</b>
      <span className="mt-1 block text-[15px] text-white/55">{platform.needs}</span>
      {asset ? (
        <GameButton href={asset.url} primary className="mt-5 w-full">
          Download {fmtSize(asset.size)}
        </GameButton>
      ) : (
        <GameButton href={release.url} primary className="mt-5 w-full">
          Open the release page
        </GameButton>
      )}
      <a href="#install" className={`mt-3 block text-center font-game text-[14px] font-semibold uppercase tracking-[0.12em] text-[#67e8f9] hover:text-white ${GAME_FOCUS}`}>
        Then follow the install steps ↓
      </a>
      <div className="mt-5 border-t border-white/10 pt-4 text-[15px] text-white/55">
        Other systems:{" "}
        {others.map((p, i) => (
          <span key={p.id}>
            {i > 0 && " · "}
            <button type="button" onClick={() => onPick(p.id)} className={`text-white underline-offset-4 hover:underline ${GAME_FOCUS}`}>
              {p.name}
            </button>
            {fileFor(p) && (
              <a href={fileFor(p).url} aria-label={`Download for ${p.name}`} className={`ml-1 text-[#67e8f9] ${GAME_FOCUS}`}>
                ↓
              </a>
            )}
          </span>
        ))}
      </div>
    </>
  );
}

function NotReady({ pending }) {
  return (
    <>
      <span className="font-game text-[13px] font-semibold uppercase tracking-[0.16em] text-[#ffd166]">Almost there</span>
      <b className="mt-1 block font-game text-[28px] font-extrabold uppercase leading-tight">
        {pending ? `${pending.name || pending.tag} is building` : "First build on its way"}
      </b>
      <p className="mt-3 text-[16px] leading-[1.6] text-white/70">
        {pending
          ? "The Windows, Mac and Linux downloads appear here automatically when the build finishes, usually within 15 minutes. Refresh this page in a little while."
          : "The first public build hasn't been published yet. Check back soon; the install steps below are ready for when it lands."}
      </p>
      <GameButton href={pending?.url || `${REPO}/releases`} className="mt-5 w-full">
        Release page on GitHub
      </GameButton>
    </>
  );
}

// ------------------------------------------------------------------ install steps
const dl = (asset, release, file) =>
  asset ? (
    <>
      Get <a href={asset.url} className="text-[#67e8f9] underline underline-offset-4 hover:text-white">{file}</a> ({fmtSize(asset.size)}). It lands in your Downloads folder.
    </>
  ) : (
    <>
      Get <b>{file}</b> from the {release ? <a href={release.url} className="text-[#67e8f9] underline underline-offset-4">release page</a> : "release page"}. It lands in your Downloads folder.
    </>
  );

const INSTALL = {
  windows: (asset, release) => [
    ["Download the Windows build", dl(asset, release, "PrismStrike-windows.zip")],
    [
      "Unzip it",
      <>
        In your Downloads folder, right-click <b>PrismStrike-windows.zip</b> and choose <b>Extract All…</b>, then <b>Extract</b>. A
        folder called <b>PrismStrike-windows</b> opens. Don't run the game from inside the zip: Windows shows the files, but the game can't
        run from there.
      </>,
    ],
    [
      "Start the game",
      <>
        Double-click <b>PrismStrike.exe</b> in that folder. Keep everything in the folder together; you can move the whole folder anywhere
        you like, for example into Documents.
      </>,
    ],
    [
      "Allow it the first time",
      <>
        Windows may show a blue box saying <b>“Windows protected your PC”</b>. Click <b>More info</b>, then <b>Run anyway</b>. This only
        happens once.
      </>,
    ],
    [
      "Allow network access",
      <>
        The first time you host a game, Windows Firewall asks about PrismStrike. Tick <b>Private networks</b> and click <b>Allow</b>, so
        friends can join you.
      </>,
    ],
    [
      "Optional: add a shortcut",
      <>
        Right-click <b>PrismStrike.exe</b>, choose <b>Show more options</b> then <b>Send to › Desktop (create shortcut)</b>.
      </>,
    ],
  ],
  macos: (asset, release) => [
    ["Download the Mac build", dl(asset, release, "PrismStrike-macos.zip")],
    [
      "Unzip it",
      <>
        Double-click <b>PrismStrike-macos.zip</b> in Downloads (Safari may already have done this for you). You get <b>PrismStrike</b>, the
        app.
      </>,
    ],
    [
      "Move it to Applications",
      <>
        Drag <b>PrismStrike</b> into the <b>Applications</b> folder in the Finder sidebar.
      </>,
    ],
    [
      "Open it the first time",
      <>
        The app isn't notarised by Apple yet, so a normal double-click is blocked once. In Applications, <b>right-click</b> (or
        Control-click) PrismStrike, choose <b>Open</b>, then click <b>Open</b> again in the box that appears.
      </>,
    ],
    [
      "macOS 15 Sequoia or later",
      <>
        If there is no Open button, click <b>Done</b>, then open <b>System Settings › Privacy &amp; Security</b>, scroll down to the
        message about PrismStrike and click <b>Open Anyway</b>. Enter your password, then <b>Open Anyway</b> once more. From then on it
        opens normally.
      </>,
    ],
    [
      "Allow network access",
      <>
        When you host a game, macOS may ask whether PrismStrike can accept incoming network connections. Click <b>Allow</b>.
      </>,
    ],
  ],
  linux: (asset, release) => [
    ["Download the Linux build", dl(asset, release, "PrismStrike-linux.zip")],
    [
      "Unzip it",
      <>
        Extract it with your file manager, or in a terminal:
        <pre className="mt-2 overflow-x-auto rounded-[3px] bg-black/40 px-4 py-3 font-mono text-[14px] text-[#67e8f9]">
          unzip ~/Downloads/PrismStrike-linux.zip -d ~/Games/PrismStrike
        </pre>
      </>,
    ],
    [
      "Make it executable",
      <>
        Some file managers drop the “run” permission. Set it once:
        <pre className="mt-2 overflow-x-auto rounded-[3px] bg-black/40 px-4 py-3 font-mono text-[14px] text-[#67e8f9]">
          chmod +x ~/Games/PrismStrike/PrismStrike.x86_64
        </pre>
        Or right-click the file, open <b>Properties › Permissions</b> and tick <b>Allow executing file as program</b>.
      </>,
    ],
    [
      "Start the game",
      <>
        Double-click <b>PrismStrike.x86_64</b> (choose <b>Run</b> if asked), or run:
        <pre className="mt-2 overflow-x-auto rounded-[3px] bg-black/40 px-4 py-3 font-mono text-[14px] text-[#67e8f9]">
          ~/Games/PrismStrike/PrismStrike.x86_64
        </pre>
      </>,
    ],
    [
      "If the window is black or it won't start",
      <>
        The game uses Vulkan. Install your GPU's Vulkan driver (on Ubuntu or Debian: <Code>sudo apt install mesa-vulkan-drivers</Code>), or
        start it with the OpenGL renderer: <Code>./PrismStrike.x86_64 --rendering-method gl_compatibility</Code>
      </>,
    ],
    [
      "Hosting over the internet",
      <>
        Invite codes need no setup. For <b>Host on LAN / by IP</b>, allow UDP port <b>7777</b> in your firewall (for example{" "}
        <Code>sudo ufw allow 7777/udp</Code>).
      </>,
    ],
  ],
};

const TROUBLE = [
  [
    "Windows says the file is dangerous, or my antivirus removed it",
    <>
      <p>
        New, unsigned games are often flagged just for being new. Restore it from your antivirus quarantine and mark it as allowed, or
        download it again. On the SmartScreen box, click <b>More info › Run anyway</b>.
      </p>
    </>,
  ],
  [
    "macOS says PrismStrike “is damaged and can't be opened”",
    <>
      <p>That is the download quarantine flag, not real damage. Open Terminal and run:</p>
      <pre className="overflow-x-auto rounded-[3px] bg-black/40 px-4 py-3 font-mono text-[14px] text-[#67e8f9]">
        xattr -dr com.apple.quarantine /Applications/PrismStrike.app
      </pre>
      <p>Then open the app again.</p>
    </>,
  ],
  [
    "The game opens to a black screen or closes straight away",
    <>
      <p>Update your graphics driver first. If it still fails, start the game with the OpenGL renderer:</p>
      <p>
        Windows: open the game folder, click the address bar, type <Code>cmd</Code> and press Enter, then run{" "}
        <Code>PrismStrike.exe --rendering-method gl_compatibility</Code>
      </p>
      <p>
        Linux: <Code>./PrismStrike.x86_64 --rendering-method gl_compatibility</Code>
      </p>
    </>,
  ],
  [
    "Link account doesn't open my browser",
    <>
      <p>
        Open <Link to="/link" className="text-[#67e8f9] underline underline-offset-4">the Link page</Link> yourself, sign in, and type the
        code the game shows. Press <b>Open again</b> in the game to retry the browser.
      </p>
    </>,
  ],
  [
    "My friend can't join with the invite code",
    <>
      <p>
        Check the code (six letters and numbers) and that you are both on the same version. If the game says <b>Could not connect to the
        host</b>, one of you is on a strict network, such as a phone hotspot or a university or office network. Try another network, or
        use <b>Host on LAN / by IP</b> with UDP port 7777 forwarded on the host's router.
      </p>
    </>,
  ],
  [
    "The mouse doesn't turn the camera, or it's too fast",
    <>
      <p>
        Click inside the game window to capture the mouse. Press <Kbd>Esc</Kbd> and open <b>Settings</b> to change mouse sensitivity,
        graphics quality and volume.
      </p>
    </>,
  ],
  [
    "Something else",
    <>
      <p>
        Open an issue on{" "}
        <a href={`${REPO}/issues`} className="text-[#67e8f9] underline underline-offset-4">
          GitHub
        </a>{" "}
        with your system and what happened. When the game is online it also sends crash reports on its own, unless you turn that off under Settings › Gameplay.
      </p>
    </>,
  ],
];
