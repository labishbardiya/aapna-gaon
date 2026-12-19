-- Local disposable demo only. All entries are fictional.
begin;
insert into mysociety.village_posts(kind,title,detail,ward_id,author_id)
select kind,title,detail,ward,'30000000-0000-4000-8000-000000000001'::uuid
from (values
 ('facility','विद्यालय का हैंडपंप','नमूना • मुख्य गेट के पास',1),
 ('area','नमूना वार्ड 1','विद्यालय से बस स्टैंड तक',null),
 ('office','नमूना पंचायत कार्यालय','ग्राम चौक के पास',null),
 ('event','ग्राम सभा · डेमो','चौपाल पर बैठक का नमूना',null),
 ('scheme','योजना की जानकारी · डेमो','यहाँ पात्रता, आवेदन और समय सीमा की जानकारी मिलेगी।',null),
 ('notice','पानी और बिजली · डेमो','यहाँ आपूर्ति और रखरखाव की सूचना मिलेगी।',null)
) as d(kind,title,detail,ward);
insert into mysociety.community_board(owner_key,kind,title,place,detail,person,phone,state) values
('sample1','donor','O+','Demo','','Demo','0000000000','active'),
('sample2','need','O+','Demo hospital','Test request','Demo','0000000000','pending'),
('sample3','found','चाबी का गुच्छा','बस स्टैंड','नीली रिंग · नमूना','Demo','0000000000','active'),
('sample4','lost','स्कूल बैग','खेल का मैदान','हरा बैग · नमूना','Demo','0000000000','pending');
commit;
