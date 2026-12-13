import { Link } from "@tanstack/react-router";
import { HEROES } from "@/lib/game/heroes";
import { BTN, STRIP, STRIP_CELL, STRIP_LABEL, STRIP_VALUE } from "./styles";

const RESULT_TONE = {
  win: "bg-[#6D4BFF] text-white",
  loss: "bg-[#FF8FB1] text-[#1A1430]",
  draw: "bg-[#1A1430] text-[#F4F2FF]",
};
const RESULT_LETTER = { win: "W", loss: "L", draw: "D" };

export default function CareerBand({ user, profile, matches, favorite, onSignIn }) {
  const favoriteHero = favorite ? HEROES.find((h) => h.id === favorite) : null;
  const recent = matches.slice(0, 6);
  const cells = [
    ["Level", profile ? `Lv ${profile.level || 1}` : "No career yet"],
    ["Favourite hero", favoriteHero?.callsign || "No matches yet"],
    [
      "Record",
      profile ? `${profile.wins || 0}W · ${profile.losses || 0}L` : "No matches yet",
    ],
    ["Matches played", profile ? profile.matches_played || 0 : "No matches yet"],
  ];

  return (
    <section className="mt-10">
      <div className="flex flex-wrap items-center justify-between gap-[30px] border-y border-[#1A1430]/30 py-[26px]">
        {user ? (
          <>
            <div>
              <h3 className="font-display text-[26px]">Level {profile?.level || 1}</h3>
              <p className="mt-1.5 text-[13px] text-[#5a5278]">
                {profile
                  ? `${profile.wins || 0}W · ${profile.losses || 0}L · ${profile.kills || 0} kills · ${
                      profile.deaths || 0
                    } deaths`
                  : "Play your first match to start a career record."}
              </p>
            </div>
            <div className="flex flex-wrap items-center gap-4">
              <div className="flex flex-wrap gap-1.5">
                {recent.length ? (
                  recent.map((match, index) => (
                    <span
                      key={match.id || index}
                      className={`px-2 py-1 text-[10px] font-semibold uppercase tracking-[0.12em] ${
                        RESULT_TONE[match.result] || RESULT_TONE.draw
                      }`}
                    >
                      {RESULT_LETTER[match.result] || "D"}
                    </span>
                  ))
                ) : (
                  <span className="text-[11px] uppercase tracking-[0.14em] text-[#8a82a8]">
                    No matches yet
                  </span>
                )}
              </div>
              <Link to="/profile" className={BTN}>
                Career
              </Link>
            </div>
          </>
        ) : (
          <>
            <div>
              <h3 className="font-display text-[26px]">Keep a career record</h3>
              <p className="mt-1.5 text-[13px] text-[#5a5278]">
                Sign in and every match saves your level, record and hero history.
              </p>
            </div>
            <button type="button" onClick={onSignIn} className={BTN}>
              Sign in
            </button>
          </>
        )}
      </div>

      <div className={`${STRIP} mt-[18px] border-t`}>
        {cells.map(([label, value]) => (
          <div key={label} className={STRIP_CELL}>
            <b className={STRIP_LABEL}>{label}</b>
            <span className={STRIP_VALUE}>{value}</span>
          </div>
        ))}
      </div>
    </section>
  );
}