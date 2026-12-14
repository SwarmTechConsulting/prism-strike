import { InviteError } from "@/lib/invite.server";
import { json } from "@/lib/game-api.server";

/** Wraps an invite route handler: InviteError becomes its status with a readable message. */
export const inviteHandler = (fn) => async (args) => {
  try {
    return await fn(args);
  } catch (e) {
    if (e instanceof InviteError) return json(e.status, { error: e.message });
    throw e;
  }
};
