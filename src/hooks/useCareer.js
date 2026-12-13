import { useEffect, useMemo, useState } from "react";
import { base44 } from "@/api/base44Client";
import { useAuth } from "@/lib/AuthContext";

export function useCareer(limit = 80) {
  const { user, isLoadingAuth } = useAuth();
  const [profile, setProfile] = useState(null);
  const [matches, setMatches] = useState([]);
  const [loading, setLoading] = useState(true);

  useEffect(() => {
    let active = true;
    if (isLoadingAuth) return () => { active = false; };
    if (!user) {
      setProfile(null);
      setMatches([]);
      setLoading(false);
      return () => { active = false; };
    }
    setLoading(true);
    (async () => {
      try {
        const [page, records] = await Promise.all([
          base44.entities.PlayerProfile.filter({ created_by_id: user.id }, { limit: 1 }),
          base44.entities.MatchRecord.filter({}, { sort: "-created_date", limit }),
        ]);
        if (!active) return;
        setProfile(page.items?.[0] || null);
        setMatches(records.items || []);
      } finally {
        if (active) setLoading(false);
      }
    })();
    return () => { active = false; };
  }, [user, isLoadingAuth, limit]);

  const favorite = useMemo(() => {
    if (!matches.length) return null;
    const counts = {};
    matches.forEach((m) => {
      counts[m.hero_id] = (counts[m.hero_id] || 0) + 1;
    });
    return Object.entries(counts).sort((a, b) => b[1] - a[1])[0][0];
  }, [matches]);

  return { user, profile, matches, favorite, loading };
}