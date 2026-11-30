-- ============================================
-- VUA-SEN307 Lab 7: Views, Stored Procedures and Triggers
-- Name: Adeniji Justice Adeyemi   Matric: VUG/SEN/24/11401
-- ============================================

USE sen307_11401;

-- Check: confirm the Enrolment columns (academic_session and semester) before
-- running the procedure and trigger below
DESCRIBE Enrolment;


-- ============================================
-- Part 1: A View
-- ============================================
CREATE OR REPLACE VIEW student_course_summary AS
SELECT s.student_id, s.matric_no, s.full_name,
       COUNT(e.course_id) AS total_courses
FROM Student s
LEFT JOIN Enrolment e ON s.student_id = e.student_id
GROUP BY s.student_id, s.matric_no, s.full_name;
-- Explanation: The view saves the Student/Enrolment join and the COUNT as a
-- named query. It stores no data of its own; each time it is used MySQL runs
-- the saved query on the current data.

-- Use it like a table
SELECT * FROM student_course_summary ORDER BY total_courses DESC;

-- Your turn: only the students with 3 or more courses
SELECT *
FROM student_course_summary
WHERE total_courses >= 3
ORDER BY total_courses DESC, full_name;
-- Explanation: The view is queried like a table, so the filter is a simple
-- WHERE on total_courses and no JOIN or GROUP BY has to be written again.
-- Why a view is better than copying the same JOIN into every query:
--   1. Reuse: the logic is written once and every query just selects from the view.
--   2. Easier to maintain: if the logic changes, only the view is edited and
--      every query that uses it is updated automatically.
--   3. Fewer mistakes: nobody can write the JOIN or GROUP BY slightly differently
--      in different places.
--   4. Simpler queries: they are shorter and easier to read.
--   5. The data is always current because the view stores nothing itself.


-- ============================================
-- Part 2: A Stored Procedure
-- ============================================
DROP PROCEDURE IF EXISTS enroll_student;
DELIMITER //
CREATE PROCEDURE enroll_student(IN p_student_id INT, IN p_course_id INT)
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM Enrolment
        WHERE student_id = p_student_id AND course_id = p_course_id
    ) THEN
        INSERT INTO Enrolment (student_id, course_id) VALUES (p_student_id, p_course_id);
        SELECT 'Enrolment successful' AS message;
    ELSE
        SELECT 'Student is already registered for this course' AS message;
    END IF;
END //
DELIMITER ;
-- Explanation: The procedure takes a student ID and a course ID. IF NOT EXISTS
-- checks whether that pair is already in Enrolment. If not, it inserts the row
-- and returns a success message; otherwise it returns an "already registered"
-- message and inserts nothing. DELIMITER // is needed so the semicolons inside
-- the procedure do not end the CREATE PROCEDURE statement early.

-- Test: pick a student and a course they are NOT yet enrolled in
-- (Ada Obi, 20231234, is not enrolled in Machine Learning, AIN305)
SET @test_student = (SELECT student_id FROM Student WHERE matric_no = '20231234');
SET @test_course  = (SELECT course_id FROM Course WHERE course_code = 'AIN305');

-- Valid call: expected "Enrolment successful"
CALL enroll_student(@test_student, @test_course);

-- Invalid (duplicate) call: expected "Student is already registered for this course"
CALL enroll_student(@test_student, @test_course);
-- Explanation: The first call inserts the new enrolment. The second call is the
-- same pair again, so IF NOT EXISTS is false and the ELSE branch runs.

-- The view reflects the new enrolment straight away (Ada Obi now has 3 courses)
SELECT * FROM student_course_summary WHERE total_courses >= 3;


-- ============================================
-- Part 3: A Trigger (maximum capacity of 40 students)
-- ============================================
DROP TRIGGER IF EXISTS trg_enrolment_capacity;
DELIMITER //
CREATE TRIGGER trg_enrolment_capacity
BEFORE INSERT ON Enrolment
FOR EACH ROW
BEGIN
    DECLARE current_count INT;

    SELECT COUNT(*) INTO current_count
    FROM Enrolment
    WHERE course_id = NEW.course_id
      AND academic_session <=> NEW.academic_session;

    IF current_count >= 40 THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'Enrolment rejected: course has reached its maximum capacity of 40 students';
    END IF;
END //
DELIMITER ;
-- Explanation: This BEFORE INSERT trigger runs for every row about to be added
-- to Enrolment, whoever adds it and however they add it. NEW refers to the row
-- being inserted. The trigger counts the students already enrolled in that
-- course for that academic session. If the count is already 40 or more,
-- SIGNAL SQLSTATE '45000' raises our own error, which cancels the INSERT.
-- (<=> is the NULL-safe equals, so the count still works if academic_session is NULL.)


-- ============================================
-- Part 4: Testing the Trigger
-- ============================================

-- 1. Create 40 temporary test students
SET SESSION cte_max_recursion_depth = 1000;
INSERT INTO Student (matric_no, full_name)
WITH RECURSIVE seq(n) AS (SELECT 1 UNION ALL SELECT n + 1 FROM seq WHERE n < 40)
SELECT CONCAT('CAP', LPAD(n, 4, '0')), CONCAT('Capacity Test ', n) FROM seq;
-- Explanation: A recursive CTE generates the numbers 1 to 40 and one student
-- (CAP0001 ... CAP0040) is inserted for each number.

-- 2. Fill one course (COS301 Operating Systems) up to exactly 40 students
SET @cap_course = (SELECT course_id FROM Course WHERE course_code = 'COS301');
SET @needed = 40 - (SELECT COUNT(*) FROM Enrolment WHERE course_id = @cap_course);
PREPARE fill FROM
'INSERT INTO Enrolment (student_id, course_id)
 SELECT student_id, ? FROM Student
 WHERE matric_no LIKE ''CAP%'' ORDER BY student_id LIMIT ?';
EXECUTE fill USING @cap_course, @needed;
DEALLOCATE PREPARE fill;

SELECT COUNT(*) AS students_in_cap_course FROM Enrolment WHERE course_id = @cap_course;
-- Explanation: @needed is how many more students the course needs to reach 40.
-- A prepared statement is used because LIMIT cannot take a variable in a normal
-- statement. It enrols that many test students. The count should now be exactly 40.

-- 3. The 41st enrolment must be rejected by the trigger
-- NOTE: this statement is EXPECTED to fail with Error 1644, which stops the script.
-- Run it on its own, take the screenshot, then run step 4 separately.
SET @extra_student = (SELECT student_id FROM Student WHERE matric_no = 'CAP0040');
CALL enroll_student(@extra_student, @cap_course);
-- Explanation: CAP0040 is not yet enrolled, so the procedure's IF NOT EXISTS
-- passes and it tries to INSERT. The BEFORE INSERT trigger sees 40 students
-- already in the course and raises Error 1644, so the INSERT is blocked.

-- 4. Remove the temporary test data
SET SQL_SAFE_UPDATES = 0;

DELETE FROM Enrolment
WHERE student_id IN (SELECT student_id FROM Student WHERE matric_no LIKE 'CAP%');

DELETE FROM Student WHERE matric_no LIKE 'CAP%';

SET SQL_SAFE_UPDATES = 1;
-- Explanation: Enrolments are deleted first because they reference the students
-- (foreign key), then the temporary students. Safe update mode is switched off
-- for the two DELETEs and back on afterwards.

-- Check that the temporary students are gone (should return 0)
SELECT COUNT(*) AS cap_students_left FROM Student WHERE matric_no LIKE 'CAP%';

-- Optional: remove the Part 2 demo enrolment (Ada Obi in AIN305) to put the
-- data back as it was before this lab
-- DELETE FROM Enrolment WHERE student_id = @test_student AND course_id = @test_course;