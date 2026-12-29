// Every email to a godview.in address with no rule of its own (support@ has
// one) comes here, and goes on to the mail-in function as it is.
export default {
  async email(message, env) {
    if (message.rawSize > 15 * 1024 * 1024) return message.setReject("This email is too big. 15 MB at most.");
    const res = await fetch(env.MAIL_URL, {
      method: "POST",
      headers: { "Content-Type": "message/rfc822", "x-mail-secret": env.MAIL_SECRET, "x-mail-to": message.to },
      body: await new Response(message.raw).arrayBuffer(),
    });
    if (res.status === 404) return message.setReject("There is no such address here.");
    if (res.status === 413) return message.setReject("This email is too big. 15 MB at most.");
    // Thrown: the sender keeps it and tries again
    if (!res.ok) throw new Error(`mail-in ${res.status}`);
  },
};
