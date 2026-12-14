const encoder = new TextEncoder();

function pdfText(value: string): string {
  return value.normalize("NFKD")
    .replace(/\p{Mark}/gu, "")
    .replace(/[^ -~]/g, "?")
    .slice(0, 58)
    .replace(/[\\()]/g, "\\$&");
}

export function certificatePdf(record: {
  donorName: string;
  hospitalName: string;
  city: string;
  bloodGroup: string;
  donationType: string;
  donatedAt: string;
  units: number;
  certificateId: string;
}): Uint8Array {
  const draw = (text: string, size: number, x: number, y: number) =>
    `BT /F1 ${size} Tf 1 0 0 1 ${x} ${y} Tm (${pdfText(text)}) Tj ET`;
  const page = [
    "0.62 0.09 0.21 RG 2 w 30 30 535 782 re S",
    "0.62 0.09 0.21 rg",
    draw("BLOODONOR", 16, 56, 757),
    draw("Blood donation certificate", 28, 56, 690),
    "0.09 0.12 0.18 rg",
    draw("Presented to", 14, 56, 625),
    draw(record.donorName, 17, 56, 593),
    draw("In recognition of your recorded blood donation.", 14, 56, 547),
    draw(`Hospital: ${record.hospitalName}`, 13, 56, 480),
    draw(`City: ${record.city}`, 13, 56, 450),
    draw(`Date: ${record.donatedAt}`, 13, 56, 420),
    draw(`Recorded blood group: ${record.bloodGroup}`, 13, 56, 390),
    draw(
      `Donation type: ${record.donationType.replaceAll("_", " ")}`,
      13,
      56,
      360,
    ),
    draw(`Units donated: ${record.units}`, 13, 56, 330),
    draw(`Certificate ID: ${record.certificateId}`, 10, 56, 103),
    "",
  ].join("\n");
  // All strings are ASCII after escaping, so character lengths are byte offsets.
  const objects = [
    "<< /Type /Catalog /Pages 2 0 R >>",
    "<< /Type /Pages /Kids [3 0 R] /Count 1 >>",
    "<< /Type /Page /Parent 2 0 R /MediaBox [0 0 595 842] /Resources << /Font << /F1 4 0 R >> >> /Contents 5 0 R >>",
    "<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>",
    `<< /Length ${page.length} >>\nstream\n${page}endstream`,
  ];
  let pdf = "%PDF-1.4\n";
  const offsets = objects.map((object, index) => {
    const offset = pdf.length;
    pdf += `${index + 1} 0 obj\n${object}\nendobj\n`;
    return String(offset).padStart(10, "0");
  });
  const xref = pdf.length;
  pdf += `xref\n0 6\n0000000000 65535 f \n`;
  for (const offset of offsets) pdf += `${offset} 00000 n \n`;
  pdf += `trailer\n<< /Size 6 /Root 1 0 R >>\nstartxref\n${xref}\n%%EOF\n`;
  return encoder.encode(pdf);
}
