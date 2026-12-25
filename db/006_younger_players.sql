-- Age groups for children and teenagers. Under 13, only a parent or guardian's consent is accepted (PDPC guidelines, 28 March 2024).
alter table private.blink_people drop constraint blink_people_age_check;
alter table private.blink_people add constraint blink_people_age_check check (age in ('Under 10','10 to 12','13 to 17','18 to 24','25 to 34','35 to 44','45 to 54','55 to 64','65 and over'));
alter table private.blink_people add constraint blink_people_guardian check (age is null or age not in ('Under 10','10 to 12') or consent_text like '%parent or guardian%');
