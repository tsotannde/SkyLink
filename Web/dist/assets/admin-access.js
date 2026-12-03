// Static prototype presentation policy. Future private APIs must verify the
// Firebase ID token and this operator identity on the server as well.
export const adminUIDs = Object.freeze(['9RrQqW4lwegQ0b1lNS7Dd8HuXp53']);
export function mayOpenWorkspace(user, claims) {
  return !!user && !user.isAnonymous && adminUIDs.includes(user.uid);
}
