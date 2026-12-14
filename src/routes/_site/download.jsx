import { createFileRoute, Link } from "@tanstack/react-router";
import { getLatestRelease } from "@/lib/server-fns";
import { BTN_LINE, BTN_SOLID, MUTED, PageHead, RULE, SectionHead } from "@/components/hub/ui";
import { fmtDate } from "@/components/hub/format";

const REPO = "https://github.com/SwarmTechConsulting/prism-strike";

// Asset names come from the release job in .github/workflows/godot.yml.
const PLATFORMS = [
  {
    id: "linux",
    name: "Linux",
    file: "PrismStrike-linux.zip",
    note: "x86_64. Unzip, then run PrismStrike.x86_64 (chmod +x it if your file manager dropped the flag).",
  },
  {
    id: "windows",
    name: "Windows",
    file: "PrismStrike-windows.zip",
    note: "64-bit. Unzip and run PrismStrike.exe. SmartScreen may warn about an unsigned app: More info, then Run anyway.",
  },
  {
    id: "macos",
    name: "macOS",
    file: "PrismStrike-macos.zip",
    note: "Universal (Apple silicon and Intel). The app is not notarised yet: right-click it and choose Open the first time.",
  },
];

export const Route = createFileRoute("/_site/download")({
  head: () => ({ meta: [{ title: "Download · Prism Strike" }] }),
  loader: () => getLatestRelease(),
  headers: () => ({ "Cache-Control": "public, s-maxage=300" }),
  component: DownloadPage,
});

const fmtSize = (bytes) => (bytes ? `${(bytes / 1024 / 1024).toFixed(0)} MB` : "");

function DownloadPage() {
  const release = Route.useLoaderData();
  const assets = new Map((release?.assets || []).map((a) => [a.name, a]));

  return (
    <>
      <PageHead cap="PC alpha" title="Download the game">
        {release ? (
          <>
            {release.name || release.tag} · released {fmtDate(release.published_at)}.{" "}
            <a href={release.url} className="underline underline-offset-4 hover:text-[#6D4BFF]">
              Release notes
            </a>
          </>
        ) : (
          <>The first public build is on its way. Until it is published, builds come from the latest CI run.</>
        )}
      </PageHead>

      <section className={`grid border-b ${RULE} md:grid-cols-3`}>
        {PLATFORMS.map((p) => {
          const asset = assets.get(p.file);
          const href = asset?.url || `${REPO}/releases/latest/download/${p.file}`;
          return (
            <div key={p.id} className={`flex flex-col border-r ${RULE} px-6 py-8 last:border-r-0`}>
              <span className="text-[10px] font-semibold uppercase tracking-[0.2em] text-[#6D4BFF]">{p.id === "linux" ? "Primary platform" : "Also available"}</span>
              <h2 className="mt-2 font-display text-[34px]">{p.name}</h2>
              <p className={`mt-3 flex-1 text-[13px] leading-[1.65] ${MUTED}`}>{p.note}</p>
              {release ? (
                <a href={href} className={`${BTN_SOLID} mt-6`}>
                  Download {fmtSize(asset?.size)}
                </a>
              ) : (
                <a href={`${REPO}/actions/workflows/godot.yml`} className={`${BTN_LINE} mt-6`}>
                  Latest CI build
                </a>
              )}
            </div>
          );
        })}
      </section>

      <section className="grid gap-12 pt-16 lg:grid-cols-2">
        <div>
          <SectionHead title="Link the game to your account" />
          <ol className="mt-4 space-y-4 text-[14px] leading-[1.65]">
            <li><b>1.</b> Start the game and press <b>Link account</b> on the title screen.</li>
            <li><b>2.</b> Your browser opens this hub on the Link page with the code already filled in. Sign in if asked and press <b>Link this PC</b>.</li>
            <li><b>3.</b> The game shows your name within a few seconds. From then on every match you play or host is recorded.</li>
          </ol>
          <p className={`mt-4 text-[13px] ${MUTED}`}>
            Linked PCs are listed on <Link to="/profile" className="underline underline-offset-4">My career</Link>, where you can sign any of them out.
          </p>
        </div>
        <div>
          <SectionHead title="Playing online" />
          <ul className={`mt-4 space-y-3 text-[14px] leading-[1.65] ${MUTED}`}>
            <li>One player hosts from the Online panel; friends on the same network see the game under LAN games.</li>
            <li>Over the internet the host shares their address. The game tries to open UDP port 7777 on the router; if that fails, forward it by hand.</li>
            <li>The host's game reports the match to the hub, so every linked player in it gets credit, even if they are not the host.</li>
            <li>Bots fill empty slots, and matches against bots count too.</li>
          </ul>
        </div>
      </section>
    </>
  );
}
