import { Link } from "@tanstack/react-router";
import { BTN, LINK } from "./styles";

export default function LobbyHeader({ user, level, onSignIn, onDeploy }) {
  return (
    <header className="flex items-center justify-between gap-4 border-b border-[#1A1430]/25 py-[26px]">
      <div>
        <span className="block font-display text-[18px] tracking-[0.14em] sm:text-[22px]">
          PRISM STRIKE
        </span>
        <span className="mt-[5px] block text-[9px] font-semibold uppercase tracking-[0.22em] text-[#6D4BFF]">
          3v3 hero arena
        </span>
      </div>
      <div className="flex items-center gap-6">
        {user ? (
          <Link to="/profile" className={LINK}>
            Career · Lv {level}
          </Link>
        ) : (
          <button
            type="button"
            onClick={onSignIn}
            className={`${LINK} border-0 bg-transparent`}
          >
            Sign in
          </button>
        )}
        <button type="button" onClick={onDeploy} className={BTN}>
          Deploy
        </button>
      </div>
    </header>
  );
}