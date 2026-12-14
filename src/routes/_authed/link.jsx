import { useState } from "react";
import { createFileRoute, Link } from "@tanstack/react-router";
import { useServerFn } from "@tanstack/react-start";
import { approveGameLink } from "@/lib/server-fns";
import { BTN_LINE, BTN_SOLID, MUTED, PageHead, RULE } from "@/components/hub/ui";

// The PC game opens this page with ?code=XXXX-XXXX. Signed-out visitors go through
// /login first (the _authed gate keeps the code in returnTo).
export const Route = createFileRoute("/_authed/link")({
  ssr: false,
  head: () => ({ meta: [{ title: "Link your game · Prism Strike" }] }),
  validateSearch: (search) => ({ code: typeof search.code === "string" ? search.code.slice(0, 16) : "" }),
  component: LinkPage,
});

function LinkPage() {
  const { code: initial } = Route.useSearch();
  const { user } = Route.useRouteContext();
  const approve = useServerFn(approveGameLink);
  const [code, setCode] = useState(initial);
  const [state, setState] = useState({ status: "idle" });

  const submit = async (event) => {
    event.preventDefault();
    setState({ status: "busy" });
    try {
      const res = await approve({ data: { code } });
      setState(res.ok ? { status: "done", ...res } : { status: "error", reason: res.reason });
    } catch {
      setState({ status: "error", reason: "Something went wrong. Try again in a moment." });
    }
  };

  if (state.status === "done") {
    return (
      <>
        <PageHead cap="Linked" title="You're in.">
          {state.device_name} is now linked to {state.display_name}. Go back to the game: it shows your name within a few
          seconds, and every match you play or host from now on is recorded.
        </PageHead>
        <div className="mt-8 flex flex-wrap gap-3">
          <Link to="/profile" className={BTN_SOLID}>
            My career
          </Link>
          <Link to="/leaderboards" className={BTN_LINE}>
            Leaderboards
          </Link>
        </div>
      </>
    );
  }

  return (
    <>
      <PageHead cap="Link your game" title="Link this PC">
        Check that the code below matches the one on your game's title screen, then link it to your account
        {user?.email ? ` (${user.email})` : ""}. Only approve codes from a game you started yourself.
      </PageHead>
      <form onSubmit={submit} className={`mt-8 max-w-[560px] border ${RULE} bg-white/50 p-6`}>
        <label htmlFor="code" className="block text-[10px] font-semibold uppercase tracking-[0.2em] text-[#6D4BFF]">
          Code from the game
        </label>
        <input
          id="code"
          value={code}
          onChange={(e) => setCode(e.target.value.toUpperCase())}
          maxLength={16}
          autoComplete="off"
          spellCheck={false}
          placeholder="ABCD-2345"
          className="mt-3 w-full border-b-2 border-[#1A1430] bg-transparent pb-2 font-display text-[44px] tracking-[0.12em] outline-none focus:border-[#6D4BFF]"
        />
        {state.status === "error" && <p className="mt-3 text-[13px] text-[#c2185b]">{state.reason}</p>}
        <div className="mt-6 flex flex-wrap items-center gap-4">
          <button type="submit" disabled={!code || state.status === "busy"} className={BTN_SOLID}>
            {state.status === "busy" ? "Linking…" : "Link this PC"}
          </button>
          <span className={`text-[12px] ${MUTED}`}>Codes expire after 10 minutes.</span>
        </div>
      </form>
    </>
  );
}
