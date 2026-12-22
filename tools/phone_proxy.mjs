// Lets one real phone reach the local Firebase emulators, which otherwise
// accept connections from this Mac only. Every other device is refused.
//   node tools/phone_proxy.mjs <Mac address> <phone address>
// Video is not included: LiveKit is set up for this Mac only.
import net from 'node:net';

const [host, phone] = process.argv.slice(2);
if (!net.isIPv4(host ?? '') || !net.isIPv4(phone ?? '')) {
  console.error('Usage: node tools/phone_proxy.mjs <Mac address> <phone address>');
  process.exit(1);
}
for (const port of [9099, 8080, 5001]) {
  net
    .createServer((client) => {
      if (client.remoteAddress !== phone) {
        console.log(`refused ${client.remoteAddress} on ${port}`);
        client.destroy();
        return;
      }
      console.log(`phone connected on ${port}`);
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
