// Lets your real phones reach the local Firebase emulators, which otherwise
// accept connections from this Mac only. Every other device is refused.
//   node tools/phone_proxy.mjs <Mac address> <phone address> [<phone address>]
// For video, LiveKit must also be started with MAC_ADDRESS=<Mac address>.
import net from 'node:net';

const [host, ...phones] = process.argv.slice(2);
if (!phones.length || ![host, ...phones].every((address) => net.isIPv4(address))) {
  console.error('Usage: node tools/phone_proxy.mjs <Mac address> <phone address> [<phone address>]');
  process.exit(1);
}
for (const port of [9099, 8080, 5001, 7880]) {
  net
    .createServer((client) => {
      if (!phones.includes(client.remoteAddress)) {
        console.log(`refused ${client.remoteAddress} on ${port}`);
        client.destroy();
        return;
      }
      console.log(`${client.remoteAddress} connected on ${port}`);
      const server = net.connect(port, '127.0.0.1');
      client.on('error', () => server.destroy());
      server.on('error', () => client.destroy());
      client.on('close', () => server.destroy());
      server.on('close', () => client.destroy());
      client.pipe(server).pipe(client);
    })
    .on('error', (error) => {
      console.error(error.message);
      process.exit(1);
    })
    .listen(port, host, () => console.log(`${host}:${port} ready`));
}
