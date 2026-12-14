import { createFileRoute, notFound } from "@tanstack/react-router";
import { getPlayer } from "@/lib/server-fns";
import CareerView from "@/components/hub/CareerView";
import { PageHead } from "@/components/hub/ui";
import { fmtDate } from "@/components/hub/format";

export const Route = createFileRoute("/_site/players/$id")({
  loader: async ({ params }) => {
    const player = await getPlayer({ data: { id: params.id } });
    if (!player) throw notFound();
    return player;
  },
  head: ({ loaderData }) => ({
    meta: [{ title: loaderData ? `${loaderData.profile.display_name} · Prism Strike` : "Player · Prism Strike" }],
  }),
  component: PlayerPage,
});

function PlayerPage() {
  const { profile, heroes, history } = Route.useLoaderData();
  return (
    <>
      <PageHead cap="Operative" title={profile.display_name}>
        Level {profile.level} · last played {fmtDate(profile.last_played_at)}
      </PageHead>
      <CareerView profile={profile} heroes={heroes} history={history} emptyHint="Nothing recorded for this player yet." />
    </>
  );
}
