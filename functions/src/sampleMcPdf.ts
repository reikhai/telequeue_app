import { degrees, PDFDocument, PDFFont, rgb, StandardFonts } from "pdf-lib";

export interface SampleMc {
  certificateId: string;
  consultationId: string;
  patientAlias: string;
  doctorAlias: string;
  reason: string;
  leaveStartDate: string;
  leaveEndDate: string;
  issuedAt: Date;
}

const SAMPLE = "SAMPLE — NOT VALID FOR OFFICIAL USE";
const PURPLE = rgb(0.34, 0.19, 0.69);
const RED = rgb(0.78, 0.24, 0.3);
const DARK = rgb(0.13, 0.09, 0.23);
const GREY = rgb(0.42, 0.4, 0.49);
const MARGIN = 56;

/** Splits text into lines that fit, breaking a word only if it is too long. */
export function wrap(
  text: string,
  font: PDFFont,
  size: number,
  width: number,
): string[] {
  const fits = (line: string) => font.widthOfTextAtSize(line, size) <= width;
  const lines: string[] = [];
  let line = "";
  for (let word of text.split(" ")) {
    if (line && fits(`${line} ${word}`)) {
      line += ` ${word}`;
      continue;
    }
    if (line) lines.push(line);
    while (!fits(word)) {
      let end = word.length - 1;
      while (!fits(word.slice(0, end))) end--;
      lines.push(word.slice(0, end));
      word = word.slice(end);
    }
    line = word;
  }
  return [...lines, line];
}

/**
 * One A4 page. It has no clinic name, signature, stamp or registration number,
 * so it cannot pass for a real certificate.
 */
export async function renderSampleMc(mc: SampleMc): Promise<Uint8Array> {
  const document = await PDFDocument.create();
  document.setTitle(`${SAMPLE} ${mc.certificateId}`);
  const regular = await document.embedFont(StandardFonts.Helvetica);
  const bold = await document.embedFont(StandardFonts.HelveticaBold);
  const page = document.addPage([595, 842]);
  const { width, height } = page.getSize();

  // Behind the text, over the whole page.
  for (const y of [40, 270, 500]) {
    page.drawText("SAMPLE", {
      x: 95,
      y,
      size: 110,
      font: bold,
      color: RED,
      opacity: 0.12,
      rotate: degrees(25),
    });
  }
  // The full notice at the top and the bottom.
  for (const y of [height - 48, 0]) {
    page.drawRectangle({ x: 0, y, width, height: 48, color: RED });
    page.drawText(SAMPLE, {
      x: (width - bold.widthOfTextAtSize(SAMPLE, 16)) / 2,
      y: y + 18,
      size: 16,
      font: bold,
      color: rgb(1, 1, 1),
    });
  }

  let y = height - 110;
  page.drawText("Sample Medical Certificate", {
    x: MARGIN,
    y,
    size: 24,
    font: bold,
    color: PURPLE,
  });
  y -= 22;
  page.drawText("TeleQueue - simulated consultation, for academic use only", {
    x: MARGIN,
    y,
    size: 11,
    font: regular,
    color: GREY,
  });
  y -= 44;

  const rows: [string, string][] = [
    ["Certificate", mc.certificateId],
    ["Consultation reference", mc.consultationId],
    ["Patient (test alias)", mc.patientAlias],
    ["Doctor (test alias)", mc.doctorAlias],
    ["Issued", `${mc.issuedAt.toISOString().slice(0, 16).replace("T", " ")} UTC`],
    ["Sample leave dates", `${mc.leaveStartDate} to ${mc.leaveEndDate}`],
    ["Reason (demo only)", mc.reason],
  ];
  const valueX = 220;
  for (const [label, value] of rows) {
    page.drawText(label, { x: MARGIN, y, size: 11, font: regular, color: GREY });
    for (const line of wrap(value, bold, 12, width - MARGIN - valueX)) {
      page.drawText(line, { x: valueX, y, size: 12, font: bold, color: DARK });
      y -= 17;
    }
    y -= 13;
  }

  y -= 16;
  const notice =
    "This document was made by a student prototype with fictional information. " +
    "It does not certify illness, is not a professional assessment, and gives no " +
    "entitlement to medical leave.";
  for (const line of wrap(notice, regular, 11, width - 2 * MARGIN)) {
    page.drawText(line, { x: MARGIN, y, size: 11, font: regular, color: DARK });
    y -= 16;
  }
  return document.save();
}
