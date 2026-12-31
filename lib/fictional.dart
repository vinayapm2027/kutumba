import 'dart:typed_data';

import 'package:image/image.dart' as img;

// Generated on the device. The recognizer receives pixels only.
const examples = {
  'Fixed deposit': [
    'Grove Demo Bank',
    'Fixed Deposit',
    'Account ending 1382',
    'Deposit amount: INR 2,50,000',
    'As of: 10 Apr 2027',
    'Maturity value: INR 2,68,000',
  ],
  'Credit card': [
    'Grove Demo Bank',
    'Credit Card',
    'Card ending 3742',
    'Credit limit: INR 3,00,000',
    'Total outstanding: INR 45,000',
    'Total amount due: INR 12,800',
    'Due date: 15 Feb 2027',
    'Minimum due: INR 640',
  ],
  'Home loan': [
    'Orchard Demo Bank',
    'Home Loan',
    'Loan ending 2468',
    'Principal outstanding: INR 18,42,600',
    'As of: 29 Jan 2027',
    'Next EMI: INR 26,400',
    'Due date: 05 Feb 2027',
  ],
  'Investment account': [
    'Orchard Demo Securities',
    'Investment portfolio',
    'Account ending 3579',
    'Invested amount: INR 1,80,000',
    'Market value: INR 2,05,600',
    'As of: 18 May 2027',
  ],
  'Mutual fund': [
    'Meadow Demo Mutual Fund',
    'Index Fund',
    'Folio ending 4832',
    'Invested value: INR 3,10,000',
    'Current value: INR 3,59,620',
    'As of: 20 Jun 2027',
    'NAV: INR 142.10',
  ],
  'Single fund details': [
    'Willow Demo Mutual Fund',
    'Folio ending 7412',
    'Invested amount: INR 1,25,000',
    'Current amount: INR 1,48,600',
    'P&L: INR 23,600',
    'XIRR: 14.20%',
    'Avg. NAV: INR 125.00',
    'Units held: 1,000',
    'Cur. NAV: INR 148.60',
  ],
};
Uint8List practiceImage(String name) {
  final lines = examples[name]!;
  final canvas = img.Image(width: 1152, height: 370 + lines.length * 108);
  final dark = img.ColorRgb8(16, 41, 38);
  final green = img.ColorRgb8(14, 83, 70);
  img.fill(canvas, color: img.ColorRgb8(255, 255, 255));
  img.fillRect(canvas, x1: 0, y1: 0, x2: 1151, y2: 22, color: green);
  img.drawString(
    canvas,
    'FICTIONAL EXAMPLE',
    font: img.arial48,
    x: 64,
    y: 98,
    color: green,
  );
  for (final (index, line) in lines.indexed) {
    img.drawString(
      canvas,
      line,
      font: img.arial48,
      x: 64,
      y: 242 + index * 108,
      color: dark,
    );
  }
  return img.encodePng(canvas);
}
