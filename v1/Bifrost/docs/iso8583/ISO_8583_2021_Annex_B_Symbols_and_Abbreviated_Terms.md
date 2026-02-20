# ISO/DIS 8583:2021(E)

Annex B (normative)
Symbols (and abbreviated terms)

## Representation abbreviations

A large part of ISO 8583 consists of the definition of data elements. Part of the definition is the description of the permissible contents such as numeric only or alphanumeric, etc. These requirements are indicated via abbreviations, which are detailed in Table B.1. These symbols and abbreviations are compatible with those specified in ISO 7372.

All fixed length “n” data elements are assumed to be right justified with leading zeroes. All other fixed length data elements are left justified with trailing spaces. In all “b” data elements, blocks of 8 bits are assumed to be left justified with trailing zeroes. All data elements are counted from left to right, i.e. the leftmost position is number 1.

Table B.1 — Representation abbreviations

| Abbreviation | Definition                                                                                                                                                                                                                                            |
| ------------ | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| ..17         | Variable length of up to maximum 17 characters. All variable length fields shall in addition contain two, three or four positions at the beginning of the data element to identify the number of positions following to the end of that data element. |
| 3            | Fixed length of three characters.                                                                                                                                                                                                                     |
| a            | Alphabetical characters, A through Z and a through z.                                                                                                                                                                                                 |
| an           | Alphabetic and numeric characters.                                                                                                                                                                                                                    |
| anp          | Alphabetic, numeric and space (pad) characters.                                                                                                                                                                                                       |
| ans          | Alphabetic, numeric and special characters.                                                                                                                                                                                                           |
| ansb         | Alphabetic, numeric, special characters and binary representation of data.                                                                                                                                                                            |
| as           | Alphabetic and special characters.                                                                                                                                                                                                                    |
| b            | Binary representation of data. (see Clause 5.1.2)                                                                                                                                                                                                     |
| CCYY         | Century and year, 0000 through 9999 (in accordance with ISO 8601-1 and ISO 8601-2).                                                                                                                                                                   |
| DD           | Day, 01 through 31.                                                                                                                                                                                                                                   |
| hh           | Hour, 00 through 23.                                                                                                                                                                                                                                  |
| LL           | Length of variable data element that follows, 01 through 99. (see Clause 5.1.1)                                                                                                                                                                       |
| LLL          | Length of variable data element that follows, 001 through 999. (see Clause 5.1.1)                                                                                                                                                                     |
| LLLL         | Length of variable data element that follows, 0001 through 9999. (see Clause 5.1.1)                                                                                                                                                                   |
| MM           | Month, 01 through 12.                                                                                                                                                                                                                                 |
| mm           | Minute, 00 through 59.                                                                                                                                                                                                                                |
| n            | Numeric digits, 0 through 9.                                                                                                                                                                                                                          |
| ns           | Numeric and special characters.                                                                                                                                                                                                                       |
| p            | Pad character (i.e. space).                                                                                                                                                                                                                           |
| s            | Special characters.                                                                                                                                                                                                                                   |
| ss           | Second, 00 through 59.                                                                                                                                                                                                                                |

ISO/DIS 8583:2021(E)

| Abbreviation | Definition                                                                                                                                                      |
| ------------ | --------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| VAR          | Variable length data element. (see Clause 5.1.1)                                                                                                                |
| xn           | Numeric data with a preceding sign of “C” for credit, “D” for debit, e.g., xn 17 in amount, net reconciliation means prefix “C” or “D” and 16 digits of amount. |
| YY           | Year, 00 through 99.                                                                                                                                            |
| z            | Tracks 2 and 3 code set as specified in ISO/IEC 4909, ISO/IEC 7811-2 and ISO/IEC 7813.                                                                          |

- Abbreviated terms
  Abbreviations when used within ISO 8583 have the following meanings:

- ATM: automatic teller machine;

- CAD: card acceptor device (also known as a terminal);

- CAT: cardholder activated terminal;

- DBM: dataset bitmap

- GMT: greenwich mean time;

- MAC: message authentication code;

- MTI: message type identifier;

- PAN: primary account number;

- PIN: personal identification number;

- RFID: radio frequency input device;

- TLV: tag-length-value format;

- URL: universal resource locator;

- UTC: universal co-ordinated time.
