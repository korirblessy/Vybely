(() => {
  const client = window.VybelySupabase;
  const photoBucket = "profile-photos";
  const photoExtensions = Object.freeze({
    "image/jpeg": "jpg",
    "image/png": "png",
    "image/webp": "webp",
    "image/avif": "avif"
  });
  const maxPhotoBytes = 5 * 1024 * 1024;
  const maxPhotoCount = 3;

  function unwrap(result) {
    if (result.error) throw result.error;
    return result.data;
  }

  async function getUser() {
    const { data, error } = await client.auth.getUser();
    if (error?.name === "AuthSessionMissingError") return null;
    if (error) throw error;
    return data.user || null;
  }

  async function getProfile(userId) {
    return unwrap(await client
      .from("profiles")
      .select("*")
      .eq("id", userId)
      .maybeSingle());
  }

  async function getMyProfile() {
    const user = await getUser();
    return user ? getProfile(user.id) : null;
  }

  function scoreProfile(profile, currentProfile) {
    const myInterests = new Set((currentProfile.interests || []).map(value => value.toLowerCase()));
    const sharedInterests = [...new Map((profile.interests || [])
      .filter(value => myInterests.has(value.toLowerCase()))
      .map(value => [value.toLowerCase(), value])).values()];
    const sharedDrink = profile.drink.trim().toLowerCase() === currentProfile.drink.trim().toLowerCase();
    return {
      ...profile,
      sharedInterests,
      sharedDrink,
      matchScore: sharedInterests.length * 3 + (sharedDrink ? 2 : 0)
    };
  }

  async function getDiscoveryProfiles() {
    const user = await getUser();
    if (!user) throw new Error("Sign in to discover profiles.");
    const currentProfile = await getProfile(user.id);
    if (!currentProfile || !currentProfile.is_active) {
      throw new Error("Complete your profile before discovering people.");
    }

    const profiles = unwrap(await client.rpc("get_discovery_profiles"));
    return profiles
      .map(profile => scoreProfile(profile, currentProfile))
      .sort((a, b) => b.matchScore - a.matchScore || a.display_name.localeCompare(b.display_name));
  }

  async function submitSwipe(targetId, action) {
    const rows = unwrap(await client.rpc("submit_swipe", {
      p_target: targetId,
      p_action: action
    }));
    return Boolean(rows?.[0]?.matched);
  }

  async function getMatches() {
    const user = await getUser();
    if (!user) throw new Error("Sign in to view your matches.");
    const matches = unwrap(await client
      .from("matches")
      .select("id,user1_id,user2_id,created_at")
      .or(`user1_id.eq.${user.id},user2_id.eq.${user.id}`)
      .order("created_at", { ascending: false }));
    if (!matches.length) return [];

    const profileIds = matches.map(match => match.user1_id === user.id ? match.user2_id : match.user1_id);
    const profiles = unwrap(await client.from("profiles").select("*").in("id", profileIds));
    const byId = new Map(profiles.map(profile => [profile.id, profile]));
    return matches
      .map(match => ({
        ...byId.get(match.user1_id === user.id ? match.user2_id : match.user1_id),
        user1_id: match.user1_id,
        user2_id: match.user2_id,
        matchId: match.id,
        matchedAt: match.created_at
      }))
      .filter(profile => profile.id);
  }

  async function getMessages(matchIds) {
    if (!matchIds.length) return [];
    return unwrap(await client
      .from("messages")
      .select("id,match_id,sender_id,body,created_at")
      .in("match_id", matchIds)
      .order("created_at", { ascending: true }));
  }

  async function sendMessage(matchId, body) {
    const text = body.trim();
    if (!text || text.length > 1000) throw new Error("Messages must be between 1 and 1000 characters.");
    const user = await getUser();
    if (!user) throw new Error("Sign in to send messages.");
    return unwrap(await client
      .from("messages")
      .insert({ match_id: matchId, sender_id: user.id, body: text })
      .select("id,match_id,sender_id,body,created_at")
      .single());
  }

  async function getNotifications() {
    const user = await getUser();
    if (!user) throw new Error("Sign in to view notifications.");
    return unwrap(await client
      .from("notifications")
      .select("id,actor_id,related_user_id,match_id,kind,title,detail,created_at,read_at")
      .eq("recipient_id", user.id)
      .order("created_at", { ascending: false }));
  }

  async function markNotificationsRead(notificationIds) {
    if (!notificationIds.length) return;
    const user = await getUser();
    if (!user) throw new Error("Sign in to update notifications.");
    unwrap(await client
      .from("notifications")
      .update({ read_at: new Date().toISOString() })
      .eq("recipient_id", user.id)
      .in("id", notificationIds)
      .is("read_at", null));
  }

  async function blockProfile(profileId) {
    const user = await getUser();
    if (!user) throw new Error("Sign in to block a profile.");
    unwrap(await client.from("blocks").insert({
      blocker_id: user.id,
      blocked_id: profileId
    }));
  }

  async function getBlockedProfiles() {
    const user = await getUser();
    if (!user) throw new Error("Sign in to view blocked profiles.");
    const rows = unwrap(await client
      .from("blocks")
      .select("blocked_id")
      .eq("blocker_id", user.id));
    return rows.map(row => row.blocked_id);
  }

  async function saveProfile(fields) {
    const user = await getUser();
    if (!user) throw new Error("Sign in to edit your profile.");
    return unwrap(await client
      .from("profiles")
      .update(fields)
      .eq("id", user.id)
      .select("*")
      .single());
  }

  async function uploadProfilePhotos(files) {
    const user = await getUser();
    if (!user) throw new Error("Sign in to upload profile photos.");
    if (files.length > maxPhotoCount) throw new Error("Choose no more than 3 profile photos.");

    const uploaded = [];
    try {
      for (const file of files) {
        const extension = photoExtensions[file.type];
        if (!extension) {
          throw new Error("Use JPEG, PNG, WebP, or AVIF photos.");
        }
        if (!file.size || file.size > maxPhotoBytes) {
          throw new Error("Each photo must be smaller than 5 MB.");
        }

        const path = `${user.id}/${crypto.randomUUID()}.${extension}`;
        const bucket = client.storage.from(photoBucket);
        const { error } = await bucket.upload(path, file, {
          cacheControl: "3600",
          contentType: file.type,
          upsert: false
        });
        if (error) throw error;

        uploaded.push({
          path,
          url: bucket.getPublicUrl(path).data.publicUrl
        });
      }
      return uploaded;
    } catch (error) {
      if (uploaded.length) {
        const { error: cleanupError } = await client.storage
          .from(photoBucket)
          .remove(uploaded.map(photo => photo.path));
        if (cleanupError) {
          throw new Error(`${error.message} Partial uploads could not be cleaned up: ${cleanupError.message}`);
        }
      }
      throw error;
    }
  }

  async function deleteProfilePhotos(paths) {
    if (!paths.length) return;
    const user = await getUser();
    if (!user) throw new Error("Sign in to manage profile photos.");
    if (paths.some(path => typeof path !== "string" || !path.startsWith(`${user.id}/`))) {
      throw new Error("You can only manage your own profile photos.");
    }
    unwrap(await client.storage.from(photoBucket).remove(paths));
  }

  window.VybelyBackend = Object.freeze({
    client,
    getUser,
    getProfile,
    getMyProfile,
    getDiscoveryProfiles,
    submitSwipe,
    getMatches,
    getMessages,
    sendMessage,
    getNotifications,
    markNotificationsRead,
    blockProfile,
    getBlockedProfiles,
    saveProfile,
    uploadProfilePhotos,
    deleteProfilePhotos
  });
})();
