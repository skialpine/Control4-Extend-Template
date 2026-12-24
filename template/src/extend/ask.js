// Asks a driver for something and waits for the answer to that request. While a controller is busy, an
// answer can take a minute, so a read goes out again under the same request ID and any answer to it counts.
// A request that changes something goes out once.
//   busy   called when an answer takes longer than `notice` ms
// The returned function takes the link (Kit or Kit.follow), command, parameters and answer name. Its
// options are read, for a request that changes nothing, quiet, to leave out `busy`, and wait.
// eslint-disable-next-line no-unused-vars
function createAsk(options) {
  "use strict";
  const {busy = () => {}, notice = 8000, wait = 35000, tries = 4, pause = 3000} = options || {};
  return async function ask(link, command, params, answer, {read, quiet, wait:limit = wait} = {}) {
    const request = String(Date.now()) + Math.random();
    const slow = setTimeout(quiet ? () => {} : busy, notice);
    try {
      for (let left = read ? tries : 1; left > 0; left--) {
        const reply = await link.call(command, {...params, request}, answer, limit);
        if (reply && reply.request === request) {
          if (reply.error) throw Error(reply.error);
          return reply;
        }
        // The controller refused it, or this answers an earlier request.
        if (reply && left > 1) await new Promise(resolve => setTimeout(resolve, pause));
      }
    } finally {
      clearTimeout(slow);
    }
    throw Error("No reply. Check the connection and refresh before trying again.");
  };
}
