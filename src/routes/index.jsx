import { useMemo, useState } from "react";
import { createFileRoute, useNavigate } from "@tanstack/react-router";
import { HEROES, heroesByClass } from "@/lib/game/heroes";
import { MODES } from "@/lib/game/modes";
import HeroDetailDialog from "@/components/game/HeroDetailDialog";
import LobbyHeader from "@/components/lobby/LobbyHeader";
import HeroSpotlight from "@/components/lobby/HeroSpotlight";
import CareerBand from "@/components/lobby/CareerBand";
import ModeSection from "@/components/lobby/ModeSection";
import RosterSection from "@/components/lobby/RosterSection";
import ClassFootnotes from "@/components/lobby/ClassFootnotes";
import { useCareer } from "@/hooks/useCareer";
import { useAuth } from "@/lib/AuthContext";

export const Route = createFileRoute("/")({
  head: () => ({
    meta: [
      { title: "Prism Strike · 3v3 Hero Arena" },
      {
        name: "description",
        content:
          "A bright, fast 3v3 hero shooter. Pick a Fighter, Mage or Healer, fill the arena with bots, and charge your ultimate.",
      },
    ],
  }),
  component: LobbyPage,
});

const AURORA =
  "radial-gradient(40% 50% at 20% 30%, rgba(255,143,177,.45), transparent 70%), radial-gradient(45% 55% at 60% 20%, rgba(109,75,255,.35), transparent 70%), radial-gradient(35% 45% at 90% 40%, rgba(120,200,255,.35), transparent 70%)";

function LobbyPage() {
  const navigate = useNavigate();
  const { user, navigateToLogin } = useAuth();
  const { profile, matches, favorite } = useCareer();
  const [modeId, setModeId] = useState("tdm");
  const [heroId, setHeroId] = useState("bulwark");
  const [classFilter, setClassFilter] = useState("all");
  const [detail, setDetail] = useState(null);

  const hero = useMemo(() => HEROES.find((h) => h.id === heroId) || HEROES[0], [heroId]);
  const mode = useMemo(() => MODES.find((m) => m.id === modeId) || MODES[0], [modeId]);
  const roster = classFilter === "all" ? HEROES : heroesByClass(classFilter);

  const deploy = () => navigate({ to: "/match", search: { mode: modeId, hero: heroId } });

  return (
    <div className="relative min-h-screen overflow-x-hidden bg-background text-foreground">
      <div
        className="dusk-drift pointer-events-none absolute -left-[10%] -top-[120px] h-[820px] w-[120%]"
        style={{ background: AURORA }}
      />

      <div className="relative px-5 sm:px-10 lg:px-20">
        <LobbyHeader
          user={user}
          level={profile?.level || 1}
          onSignIn={navigateToLogin}
          onDeploy={deploy}
        />

        <HeroSpotlight hero={hero} mode={mode} onDeploy={deploy} />

        <CareerBand
          user={user}
          profile={profile}
          matches={matches}
          favorite={favorite}
          onSignIn={navigateToLogin}
        />

        <ModeSection modes={MODES} modeId={modeId} onSelect={setModeId} />

        <RosterSection
          roster={roster}
          heroId={heroId}
          classFilter={classFilter}
          onFilter={setClassFilter}
          onSelect={setHeroId}
          onDossier={setDetail}
        />

        <ClassFootnotes />
      </div>

      <HeroDetailDialog
        hero={detail}
        open={Boolean(detail)}
        onOpenChange={(open) => !open && setDetail(null)}
        onSelect={setHeroId}
      />
    </div>
  );
}