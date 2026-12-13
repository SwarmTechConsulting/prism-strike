import { createFileRoute } from "@tanstack/react-router";
import MatchScreen from "@/components/game/MatchScreen";

export const Route = createFileRoute("/_authed/match")({
  ssr: false,
  validateSearch: (search) => ({
    mode: search.mode,
    hero: search.hero,
  }),
  component: MatchRoute,
});

function MatchRoute() {
  const { mode, hero } = Route.useSearch();
  return <MatchScreen modeId={mode} heroId={hero} />;
}