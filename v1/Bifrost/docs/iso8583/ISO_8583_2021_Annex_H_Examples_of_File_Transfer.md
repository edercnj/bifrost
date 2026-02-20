**Annex H**** ****(Informative)**


**Examples**** ****of**** ****file**** ****Transfer**





- **File**** ****transfer**** ****management**


- **Example**** ****of**** ****a**** ****file**** ****transfer**


The example gives the specific messages sent and the actual contents of the key message data elements, although any other data elements may also be sent.

This example shows how a file transfer is managed. The example provides the specific messages sent and the actual contents of the key message data elements, although any other data elements may also be sent.

The following parameters are assumed:

- file transfer is initiated by the card issuer;


- transfer consists of 2 files.


Table H.1 gives the details of how the Data record data element is configured for each file. Figure

H.1 shows the messages flows and Table H.2 to Table H.7 give the relevant data element contents.

**Table**** ****H.1**** ****—**** ****File**** ****transfer**** ****details**


| **Transfer**** ****details** | **File**** ****1** | **File**** ****2** |
| --- | --- | --- |
| Length of file (bytes) | 5120 | 1400 |
| Number of elementary data records | 20 | 14 |
| Frequency of acknowledgement | 1 | After final message |





**Figure**** ****H.1**** ****—**** ****Example**** ****file**** ****transfer**



**Table**** ****H.2 —**** ****Start**** ****of**** ****file**** ****transfer**


| **MTI** | **Bit** | **Data**** ****element**** ****name** | **Value** | **Meaning** |
| --- | --- | --- | --- | --- |
| 804 | Card issuer to acquirer | Card issuer to acquirer | Card issuer to acquirer | Card issuer to acquirer |
| 804 | 24 | Function code | 841 | Start file transfer |
| 804 | 25 | Message reason code | 8000 | Start transfer, no recovery procedure |
| 804 | 69 | Batch/file transfer control data |  |  |
| 804 | 69 | Batch/file transfer message count | 00000003 | Number of messages in the files |
| 804 | 69 | Batch/file transfer file identification | ..test file 1 | File name |
| 804 | 70 | File transfer description data |  |  |



|  |  | File transfer file size | 005120 | File size in bytes |
| --- | --- | --- | --- | --- |
|  |  | File transfer elementary data record count | 000020 | Number of elementary records in file |
|  |  | File transfer remaining data record count | 000020 | Remaining number of elementary records |
| 814 | Acquirer to card issuer | Acquirer to card issuer | Acquirer to card issuer | Acquirer to card issuer |
| 814 | 24 | Function code | 841 | Start file transfer |
| 814 | 39 | Action code | 8000 | Accepted |
| 814 | 69 | Batch/file transfer control data |  |  |
| 814 | 69 | Batch/file transfer message count | 00000003 | Number of messages in the file |
| 814 | 69 | Batch/file transfer file identification | ..test file 1 | File name |
| 814 | 70 | File transfer description data |  |  |
| 814 | 70 | File transfer file size | 005120 | File size in bytes |
| 814 | 70 | File transfer elementary data record count | 000020 | Number of elementary records in file |
| 814 | 70 | File transfer remaining data record count | 000020 | Remaining number of elementary records |

**Table**** ****H.3 —**** ****Transfer**** ****of**** ****file**** ****1**


| MTI | Bit | Data element name | Value | Meaning |
| --- | --- | --- | --- | --- |
| 362 | Card issuer to acquirer | Card issuer to acquirer | Card issuer to acquirer | Card issuer to acquirer |
| 362 | 68 | Batch/file transfer message control |  |  |
| 362 | 68 | Batch/file transfer acknowledgement code | 1 | Acknowledgement required |
| 362 | 68 | Batch/file transfer message sequence number | 00000001 | 1st message |
| 362 | 69 | Batch/file transfer control data |  |  |
| 362 | 69 | Batch/file transfer message count | 00000003 | Number of messages in the file |
| 362 | 69 | Batch/file transfer file identification | ..test file 1 | File name |
| 362 | 70 | File transfer description data |  |  |
| 362 | 70 | File transfer file size | 005120 | File size in bytes |
| 362 | 70 | File transfer elementary data record count | 000020 | Number of elementary records in file |
| 362 | 70 | File transfer remaining data record count | 000014 | Remaining number of elementary records |
| 362 | 72 | Data record |  | Contains the first 6 elementary data records |
| 372 | Acquirer to card issuer | Acquirer to card issuer | Acquirer to card issuer | Acquirer to card issuer |
| 372 | 68 | Batch/file transfer message control |  |  |
| 372 | 68 | Batch/file transfer acknowledgement code | 3 | Positive acknowledgement |
| 372 | 68 | Batch/file transfer message sequence number | 00000001 | 1st message |
| 362 | Card issuer to acquirer | Card issuer to acquirer | Card issuer to acquirer | Card issuer to acquirer |
| 362 | 68 | Batch/file transfer message control |  |  |
| 362 | 68 | Batch/file transfer acknowledgement code | 1 | Acknowledgement required |
| 362 | 68 | Batch/file transfer message sequence number | 00000002 | 2nd message |



|  | 69 | Batch/file transfer control data |  |  |
| --- | --- | --- | --- | --- |
|  | 69 | Batch/file transfer message count | 00000003 | Number of messages in the file |
|  | 69 | Batch/file transfer file identification | ..test file 1 | File name |
|  | 70 | File transfer description data |  |  |
|  | 70 | File transfer file size | 005120 | File size in bytes |
|  | 70 | File transfer elementary data record count | 000020 | Number of elementary records in file |
|  | 70 | File transfer remaining data record count | 000008 | Remaining number of elementary records |
|  | 72 | Data record |  | Contains the 6 subsequent elementary data records |
| 372 | Acquirer to card issuer | Acquirer to card issuer | Acquirer to card issuer | Acquirer to card issuer |
| 372 | 68 | Batch/file transfer message control |  |  |
| 372 | 68 | Batch/file transfer acknowledgement code | 3 | Positive acknowledgement |
| 372 | 68 | Batch/file transfer message sequence number | 00000002 | 2nd message |
| 362 | Card issuer to acquirer | Card issuer to acquirer | Card issuer to acquirer | Card issuer to acquirer |
| 362 | 68 | Batch/file transfer message control |  |  |
| 362 | 68 | Batch/file transfer acknowledgement code | 1 | Acknowledgement required |
| 362 | 68 | Batch/file transfer message sequence number | 00000003 | 3rd message |
| 362 | 69 | Batch/file transfer control data |  |  |
| 362 | 69 | Batch/file transfer message count | 00000003 | Number of messages in the file |
| 362 | 69 | Batch/file transfer file identification | ..test file 1 | File name |
| 362 | 70 | File transfer description data |  |  |
| 362 | 70 | File transfer file size | 005120 | File size in bytes |
| 362 | 70 | File transfer elementary data record count | 000020 | Number of elementary records in file |
| 362 | 70 | File transfer remaining data record count | 000000 | Remaining number of elementary records |
| 362 | 72 | Data record |  | Contains the 8 subsequent elementary data records |
| 372 | Acquirer to card issuer | Acquirer to card issuer | Acquirer to card issuer | Acquirer to card issuer |
| 372 | 68 | Batch/file transfer message control |  |  |
| 372 | 68 | Batch/file transfer acknowledgement code | 3 | Positive acknowledgement |
| 372 | 68 | Batch/file transfer message sequence number | 00000003 | 3rd message |

Table H.4End of card issuer file transfer



| MTI | Bit | Data element name | Value | Meaning |
| --- | --- | --- | --- | --- |
| 844 | Card issuer to acquirer | Card issuer to acquirer | Card issuer to acquirer | Card issuer to acquirer |
| 844 | 24 | Function code | 842 | End file transfer |
| 844 | 25 | Message reason code | 8002 | End file |
| 844 | 69 | Batch/file transfer control data |  |  |
| 844 | 69 | Batch/file transfer message count | 00000003 | Number of messages in the file |
| 844 | 69 | Batch/file transfer file identification | ..test file 1 | File name |



|  | 70 | File transfer description data |  |  |
| --- | --- | --- | --- | --- |
|  | 70 | File transfer file size | 005120 | File size in bytes |
|  | 70 | File transfer elementary data record count | 000020 | Number of elementary records in file |
|  | 70 | File transfer remaining data record count | 000000 | Remaining number of elementary records |


**Table**** ****H.5**** ****—**** ****Start**** ****of**** ****card**** ****issuer**** ****file**** ****transfer**


| MTI | Bit | Data element name | Value | Meaning |
| --- | --- | --- | --- | --- |
| 804 | Card issuer to acquirer | Card issuer to acquirer | Card issuer to acquirer | Card issuer to acquirer |
| 804 | 24 | Function code | 841 | Start file transfer |
| 804 | 25 | Message reason code | 8000 | Start transfer, no recovery procedure |
| 804 | 69 | Batch/file transfer control data |  |  |
| 804 | 69 | Batch/file transfer message count | 00000002 | Number of messages in the files |
| 804 | 69 | Batch/file transfer file identification | ..test file 2 | File name |
| 804 | 70 | File transfer description data |  |  |
| 804 | 70 | File transfer file size | 001400 | File size in bytes |
| 804 | 70 | File transfer elementary data record count | 000014 | Number of elementary records in file |
| 804 | 70 | File transfer remaining data record count | 000014 | Remaining number of elementary records |
| 814 | Acquirer to card issuer | Acquirer to card issuer | Acquirer to card issuer | Acquirer to card issuer |
| 814 | 24 | Function code | 841 | Start file transfer |
| 814 | 39 | Action code | 8000 | Accepted |
| 814 | 69 | Batch/file transfer control data |  |  |
| 814 | 69 | Batch/file transfer message count | 00000002 | Number of messages in the file |
| 814 | 69 | Batch/file transfer file identification | ..test file 2 | File name |
| 814 | 70 | File transfer description data |  |  |
| 814 | 70 | File transfer file size | 001400 | File size in bytes |
| 814 | 70 | File transfer elementary data record count | 000014 | Number of elementary records in file |
| 814 | 70 | File transfer remaining data record count | 000014 | Remaining number of elementary records |


**Table**** ****H.6 —**** ****Transfer**** ****file**** ****2**


| MTI | Bit | Data element name | Value | Meaning |
| --- | --- | --- | --- | --- |
| 362 | Card issuer to acquirer | Card issuer to acquirer | Card issuer to acquirer | Card issuer to acquirer |
| 362 | 68 | Batch/file transfer message control |  |  |
| 362 | 68 | Batch/file transfer acknowledgement code | 0 | No acknowledgement required |
| 362 | 68 | Batch/file transfer message sequence number | 00000001 | 1st message |
| 362 | 69 | Batch/file transfer control data |  |  |
| 362 | 69 | Batch/file transfer message count | 00000002 | Number of messages in the file |



|  |  | Batch/file transfer file identification | ..test file 2 | File name |
| --- | --- | --- | --- | --- |
|  | 70 | File transfer description data |  |  |
|  | 70 | File transfer file size | 001400 | File size in bytes |
|  | 70 | File transfer elementary data record count | 000014 | Number of elementary records in file |
|  | 70 | File transfer remaining data record count | 000004 | Remaining number of elementary records |
|  | 72 | Data record |  | Contains the first 10 elementary data records |
| 362 | Card issuer to acquirer | Card issuer to acquirer | Card issuer to acquirer | Card issuer to acquirer |
| 362 | 68 | Batch/file transfer message control |  |  |
| 362 | 68 | Batch/file transfer acknowledgement code | 2 | Acknowledgement required, end of transfer |
| 362 | 68 | Batch/file transfer message sequence number | 00000002 | 2nd message |
| 362 | 69 | Batch/file transfer control data |  |  |
| 362 | 69 | Batch/file transfer message count | 00000002 | Number of messages in the file |
| 362 | 69 | Batch/file transfer file identification | ..test file 2 | File name |
| 362 | 70 | File transfer description data |  |  |
| 362 | 70 | File transfer file size | 001400 | File size in bytes |
| 362 | 70 | File transfer elementary data record count | 000014 | Number of elementary records in file |
| 362 | 70 | File transfer remaining data record count | 000000 | Remaining number of elementary records |
| 362 | 72 | Data record |  | Contains the last 4 elementary data records |
| 372 | Acquirer to card issuer | Acquirer to card issuer | Acquirer to card issuer | Acquirer to card issuer |
| 372 | 68 | Batch/file transfer message control |  |  |
| 372 | 68 | Batch/file transfer acknowledgement code | 4 | Positive acknowledgement, end of transfer |
| 372 | 68 | Batch/file transfer message sequence number | 00000002 | 2nd message |

**Table**** ****H.7 —**** ****End**** ****of card**** ****issuer**** ****file**** ****transfer**


| MTI | Bit | Data element name | Value | Meaning |
| --- | --- | --- | --- | --- |
| 844 | Card issuer to acquirer | Card issuer to acquirer | Card issuer to acquirer | Card issuer to acquirer |
| 844 | 24 | Function code | 842 | End file transfer |
| 844 | 25 | Message reason code | 8002 | End batch |
| 844 | 69 | Batch/file transfer control data |  |  |
| 844 | 69 | Batch/file transfer message count | 00000002 | Number of messages in the file |
| 844 | 69 | Batch/file transfer file identification | ..test file 2 | File name |
| 844 | 70 | File transfer description data |  |  |
| 844 | 70 | File transfer file size | 001400 | File size in bytes |
| 844 | 70 | File transfer elementary data record count | 000014 | Number of elementary records in file |
| 844 | 70 | File transfer remaining data record count | 000000 | Remaining number of elementary records |

