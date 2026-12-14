import { createFileRoute, Outlet } from "@tanstack/react-router";
import HubChrome from "@/components/hub/HubChrome";

// Public hub pages (home, download, leaderboards, hero stats, players, matches).
export const Route = createFileRoute("/_site")({
  component: () => (
    <HubChrome>
      <Outlet />
    </HubChrome>
  ),
});
