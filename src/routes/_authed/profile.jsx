import { useState } from "react";
import { createFileRoute, Link, useRouter } from "@tanstack/react-router";
import { useServerFn } from "@tanstack/react-start";
import { toast } from "sonner";
import { getMyCareer, renameMe, revokeDevice } from "@/lib/server-fns";
import CareerView from "@/components/hub/CareerView";
import { BTN_LINE, BTN_SOLID, MUTED, PageHead, RULE, SectionHead } from "@/components/hub/ui";
import { fmtDate } from "@/components/hub/format";
import { FOCUS } from "@/components/lobby/styles";

export const Route = createFileRoute("/_authed/profile")({
  ssr: false,
  head: () => ({ meta: [{ title: "My career · Prism Strike" }] }),
  loader: () => getMyCareer(),
  component: ProfilePage,
});

function ProfilePage() {
  const { profile, heroes, history, devices } = Route.useLoaderData();
  const router = useRouter();

  return (
    <>
      <PageHead cap="My career" title={<NameEditor name={profile.display_name} onSaved={() => router.invalidate()} />}>
        This is the name other players see on the leaderboards and in match results.{" "}
        <Link to="/players/$id" params={{ id: profile.id }} className="underline underline-offset-4 hover:text-[#6D4BFF]">
          View your public page
        </Link>
      </PageHead>

      <CareerView
        profile={profile}
        heroes={heroes}
        history={history}
        emptyHint="Link the PC game below, then play or host a match: it shows up here when the match ends."
      />

      <section className="pt-14">
        <SectionHead
          title="Linked PCs"
          right={
            <Link to="/download" className={BTN_LINE}>
              Get the game
            </Link>
          }
        >
          A linked game records your matches. To link one, press Link account on the game's title screen.
        </SectionHead>
        {devices.length === 0 ? (
          <p className={`py-6 text-[13px] ${MUTED}`}>No PCs linked yet.</p>
        ) : (
          <ul>
            {devices.map((d) => (
              <DeviceRow key={d.id} device={d} onRevoked={() => router.invalidate()} />
            ))}
          </ul>
        )}
      </section>
    </>
  );
}

function NameEditor({ name, onSaved }) {
  const rename = useServerFn(renameMe);
  const [editing, setEditing] = useState(false);
  const [value, setValue] = useState(name);
  const [busy, setBusy] = useState(false);

  if (!editing) {
    return (
      <span className="inline-flex flex-wrap items-baseline gap-4">
        {name}
        <button
          type="button"
          onClick={() => {
            setValue(name);
            setEditing(true);
          }}
          className={`text-[11px] font-semibold uppercase tracking-[0.18em] text-[#6D4BFF] ${FOCUS}`}
        >
          Rename
        </button>
      </span>
    );
  }

  const save = async (event) => {
    event.preventDefault();
    setBusy(true);
    try {
      await rename({ data: { display_name: value } });
      toast.success("Name updated");
      setEditing(false);
      onSaved();
    } catch (error) {
      toast.error(error?.message?.includes("characters") ? error.message : "Use 2 to 24 letters, numbers, spaces, dots, dashes or underscores.");
    } finally {
      setBusy(false);
    }
  };

  return (
    <form onSubmit={save} className="flex flex-wrap items-center gap-3">
      <input
        autoFocus
        value={value}
        maxLength={24}
        onChange={(e) => setValue(e.target.value)}
        aria-label="Display name"
        className="w-full max-w-[420px] border-b-2 border-[#6D4BFF] bg-transparent font-display outline-none"
      />
      <button type="submit" disabled={busy} className={BTN_SOLID}>
        Save
      </button>
      <button type="button" onClick={() => setEditing(false)} className={BTN_LINE}>
        Cancel
      </button>
    </form>
  );
}

function DeviceRow({ device, onRevoked }) {
  const revoke = useServerFn(revokeDevice);
  const [busy, setBusy] = useState(false);
  return (
    <li className={`flex flex-wrap items-center justify-between gap-3 border-b ${RULE} py-4`}>
      <span>
        <span className="block font-display text-[17px]">{device.device_name}</span>
        <span className={`text-[12px] ${MUTED}`}>
          Linked {fmtDate(device.linked_at)}
          {device.last_used_at && ` · last seen ${fmtDate(device.last_used_at)}`}
        </span>
      </span>
      <button
        type="button"
        disabled={busy}
        onClick={async () => {
          setBusy(true);
          try {
            await revoke({ data: { id: device.id } });
            toast.success(`${device.device_name} signed out`);
            onRevoked();
          } catch {
            toast.error("Could not sign that PC out. Try again.");
            setBusy(false);
          }
        }}
        className={BTN_LINE}
      >
        Sign out
      </button>
    </li>
  );
}
