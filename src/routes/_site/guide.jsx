import { createFileRoute, Link } from "@tanstack/react-router";
import { CLASS_INFO, CLASS_ORDER, heroesByClass } from "@/lib/game/heroes";
import { GAME_FOCUS } from "@/components/hub/HubChrome";
import { Callout, Code, Eyebrow, GameButton, Kbd, Panel, Steps } from "@/components/hub/game";
import { CONTROLS, ROLE_ICON } from "@/components/hub/gameData";

export const Route = createFileRoute("/_site/guide")({
  staticData: { tone: "game" },
  head: () => ({
    meta: [
      { title: "How to play · Prism Strike" },
      { name: "description", content: "Controls, your first match, linking your account and playing online with friends." },
    ],
  }),
  component: GuidePage,
});

const SECTIONS = [
  ["start", "Before you start"],
  ["controls", "Controls"],
  ["first-match", "Your first match"],
  ["link", "Link your account"],
  ["friends", "Play with friends"],
  ["lan", "LAN and direct IP"],
  ["roles", "Roles and heroes"],
  ["career", "Career and leaderboards"],
];

function GuidePage() {
  return (
    <>
      <section className="relative isolate overflow-hidden border-b border-white/10">
        <img src="/media/shot-in-match.jpg" alt="" className="absolute inset-0 -z-20 h-full w-full object-cover opacity-45" />
        <div className="absolute inset-0 -z-10 bg-[linear-gradient(90deg,#0b0718_0%,rgba(11,7,24,.85)_45%,rgba(11,7,24,.45)_100%),linear-gradient(0deg,#0b0718,transparent_55%)]" />
        <div className="title-rise mx-auto max-w-[1320px] px-5 py-14 sm:px-10 lg:py-20">
          <Eyebrow>Field manual</Eyebrow>
          <h1 className="mt-4 font-game text-[46px] font-extrabold uppercase leading-[0.95] sm:text-[72px]">How to play</h1>
          <p className="mt-5 max-w-[560px] text-[18px] leading-[1.6] text-white/75">
            Everything from the first launch to hosting a match for your friends. Button names are written exactly as they
            appear in the game.
          </p>
        </div>
      </section>

      <div className="mx-auto grid max-w-[1320px] gap-10 px-5 py-12 sm:px-10 lg:grid-cols-[220px_1fr] lg:py-16">
        <nav aria-label="On this page" className="hidden lg:block">
          <ol className="sticky top-24 space-y-1 border-l-2 border-white/10">
            {SECTIONS.map(([id, label], i) => (
              <li key={id}>
                <a
                  href={`#${id}`}
                  className={`-ml-[2px] block border-l-2 border-transparent py-2 pl-4 font-game text-[14px] font-semibold uppercase tracking-[0.08em] text-white/55 hover:border-[#67e8f9] hover:text-white ${GAME_FOCUS}`}
                >
                  <span className="mr-2 text-[#a78bfa]">{String(i + 1).padStart(2, "0")}</span>
                  {label}
                </a>
              </li>
            ))}
          </ol>
        </nav>

        <div className="min-w-0 space-y-16">
          <Block id="start" n={1} title="Before you start">
            <p>
              You need the game on your PC. If you haven't got it yet, the download page has a build for Windows, macOS and Linux
              with install steps for each, including the one-time security prompt.
            </p>
            <div className="mt-5 flex flex-wrap gap-3">
              <GameButton to="/download" primary>
                Download and install
              </GameButton>
            </div>
            <p className="mt-5">
              When the game opens you land on the <b>title screen</b>: <b>PLAY</b>, <b>HEROES</b>, <b>SETTINGS</b> and <b>QUIT</b> on the
              left, and the <b>Web hub</b> card in the bottom-right corner. Open <b>SETTINGS</b> first if you want to change mouse
              sensitivity, graphics quality, window mode or volume.
            </p>
          </Block>

          <Block id="controls" n={2} title="Controls">
            <div className="grid gap-x-8 gap-y-2 sm:grid-cols-2">
              {CONTROLS.map(([key, action]) => (
                <div key={key} className="flex items-center justify-between gap-4 border-b border-white/10 py-2">
                  <span className="text-white/75">{action}</span>
                  <Kbd>{key}</Kbd>
                </div>
              ))}
            </div>
            <p className="mt-4 text-white/60">
              Your ability (<Kbd>E</Kbd>) recharges over time. Your ultimate (<Kbd>Q</Kbd>) charges as you deal damage; the HUD shows
              when it is ready.
            </p>
          </Block>

          <Block id="first-match" n={3} title="Your first match (against bots)">
            <Steps
              steps={[
                ["Press PLAY", "On the title screen."],
                ["Pick a mode and a map", <>Choose any of the four modes and three maps, then press <b>CHOOSE HERO ›</b>.</>],
                ["Pick a hero", "Click a portrait along the bottom to see their weapon, ability and ultimate on the right."],
                ["Set the bots", <>Choose <b>EASY</b>, <b>NORMAL</b> or <b>HARD</b> under Bot difficulty.</>],
                ["Press LOCK IN", "The match starts. Bots take the other five slots: two team-mates and three opponents."],
              ]}
            />
            <figure className="mt-6 overflow-hidden border border-white/10">
              <img src="/media/shot-hero-select.jpg" alt="The Choose your hero screen with the Play online panel on the left and LOCK IN on the right" loading="lazy" className="w-full" />
              <figcaption className="bg-[#100b24] px-4 py-3 text-[14px] text-white/55">
                Choose your hero. The Play online panel on the left is where you host or join friends.
              </figcaption>
            </figure>
            <p className="mt-5">
              During the match, hold <Kbd>Tab</Kbd> for the scoreboard and press <Kbd>Esc</Kbd> to pause, change settings or leave. When
              it ends, the results screen lets you play again or change hero.
            </p>
          </Block>

          <Block id="link" n={4} title="Link your account">
            <p>
              Linking connects the game on this PC to your hub account, so your matches build a career and count toward the
              leaderboards. You only do it once per PC.
            </p>
            <Steps
              steps={[
                ["Press LINK ACCOUNT", "On the Web hub card in the bottom-right of the title screen. The card shows a short code."],
                [
                  "Approve it in your browser",
                  <>
                    Your browser opens the hub's Link page with the code filled in. Sign in if asked and press <b>Link this PC</b>. If the
                    browser didn't open, go to <Link to="/link" className="text-[#67e8f9] underline underline-offset-4">the Link page</Link> and type the code.
                  </>,
                ],
                ["Back in the game", <>Within a few seconds the card changes to <b>HUB · YOUR NAME</b> with your level and wins.</>],
              ]}
            />
            <Callout title="Good to know">
              The game keeps the link until you press <b>SIGN OUT</b> on the card, or remove the PC under{" "}
              <Link to="/profile" className="underline underline-offset-4">My career</Link>. Change your display name there too.
            </Callout>
          </Block>

          <Block id="friends" n={5} title="Play with friends (invite code)">
            <p>
              The easiest way to play together. One player hosts and gets a six-character code; friends type it in. Nobody needs to
              open ports or know an IP address. Up to six players, three per team, and bots fill any empty slots.
            </p>
            <div className="grid gap-6 xl:grid-cols-2">
              <Panel className="p-6">
                <b className="font-game text-[18px] font-bold uppercase tracking-[0.08em] text-[#ffd166]">If you host</b>
                <div className="mt-4">
                  <Steps
                    steps={[
                      ["PLAY, pick mode and map, CHOOSE HERO ›", "You land on the hero screen with the PLAY ONLINE panel on the left."],
                      ["Type your name", <>Under <b>Your name</b>, so friends know who is who.</>],
                      ["Press Host with invite code", <>A code such as <Code>K7QF2M</Code> appears. Press <b>Copy code</b> and send it to your friends.</>],
                      ["Pick your hero, press LOCK IN", <>The panel lists both teams and who has picked. Use <b>Switch team</b> or <b>Change mode or map</b> if you want.</>],
                      ["Press Start match", "When everyone has locked in."],
                    ]}
                  />
                </div>
              </Panel>
              <Panel className="p-6">
                <b className="font-game text-[18px] font-bold uppercase tracking-[0.08em] text-[#67e8f9]">If you join</b>
                <div className="mt-4">
                  <Steps
                    steps={[
                      ["PLAY, then CHOOSE HERO ›", "The mode and map don't matter: you get the host's."],
                      ["Type your name", <>Under <b>Your name</b>.</>],
                      ["Enter the code", <>Type it under <b>Join with a code</b> and press <b>Join</b>. You appear in the host's lobby.</>],
                      ["Pick your hero, press LOCK IN", "Then wait for the host to start. Use Switch team to change sides."],
                    ]}
                  />
                </div>
              </Panel>
            </div>
            <Callout tone="warn" title="“Could not connect to the host”">
              Everyone must be on the same game version. A few networks (phone hotspots, some university and office networks) block
              direct connections; try another network, or use LAN / direct IP below.
            </Callout>
          </Block>

          <Block id="lan" n={6} title="LAN and direct IP">
            <p>
              For LAN parties, or if invite codes don't work on your network. The host presses <b>Host on LAN / by IP</b>; the panel
              then shows the addresses friends can use.
            </p>
            <ul className="list-none space-y-3">
              <li>
                <b className="text-white">Same network:</b> friends see the game under <b>Games on your network</b> and click it to join.
              </li>
              <li>
                <b className="text-white">Over the internet:</b> friends type the host's address under <b>Join by address (IP or
                IP:port)</b>. The game tries to open UDP port <b>7777</b> on the host's router automatically (UPnP) and shows the public
                address when it works. If not, forward UDP 7777 to the host's PC in the router settings.
              </li>
              <li>
                <b className="text-white">Firewall:</b> allow PrismStrike when Windows or macOS asks, or open UDP 7777 on Linux.
              </li>
            </ul>
          </Block>

          <Block id="roles" n={7} title="Roles and heroes">
            <p>Each team has one of each role, so pick the role your team is missing.</p>
            <div className="grid gap-4 md:grid-cols-3">
              {CLASS_ORDER.map((id) => {
                const role = CLASS_INFO[id];
                return (
                  <Panel key={id} className="p-5">
                    <span className="font-game text-[20px] font-bold uppercase" style={{ color: role.color }}>
                      {ROLE_ICON[id]} {role.name}
                    </span>
                    <p className="mt-1 text-[15px] text-white/60">{role.summary}</p>
                    <p className="mt-3 font-game text-[15px] font-semibold uppercase tracking-[0.08em] text-white/85">
                      {heroesByClass(id).map((h) => h.callsign).join(" · ")}
                    </p>
                  </Panel>
                );
              })}
            </div>
            <p>
              See every hero's kit from <b>HEROES</b> on the title screen, or their win rates on{" "}
              <Link to="/heroes" className="text-[#67e8f9] underline underline-offset-4">Hero stats</Link>.
            </p>
          </Block>

          <Block id="career" n={8} title="Career and leaderboards">
            <ul className="list-none space-y-3">
              <li>When a match ends, the host's game sends the result to the hub. Every linked player in it gets credit, host or not.</li>
              <li>You earn XP for every match, plus more for winning, eliminations, damage, healing and MVP. Every 600 XP is a level.</li>
              <li>Matches against bots count. Unlinked players and bots appear in match pages but don't get a career.</li>
              <li>If the host is offline when a match ends, the result waits on the host's PC and uploads the next time their game is online.</li>
            </ul>
            <div className="flex flex-wrap gap-3">
              <GameButton to="/profile">My career</GameButton>
              <GameButton to="/leaderboards">Leaderboards</GameButton>
            </div>
          </Block>
        </div>
      </div>
    </>
  );
}

function Block({ id, n, title, children }) {
  return (
    <section id={id} className="scroll-mt-24">
      <span className="font-game text-[14px] font-semibold uppercase tracking-[0.2em] text-[#a78bfa]">{String(n).padStart(2, "0")}</span>
      <h2 className="mt-1 font-game text-[32px] font-extrabold uppercase leading-none sm:text-[40px]">{title}</h2>
      <div className="mt-5 space-y-5 text-[17px] leading-[1.65] text-white/75">{children}</div>
    </section>
  );
}
