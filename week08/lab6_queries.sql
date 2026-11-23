-- VUA-SEN307 Lab 6: Aggregate Functions, Grouping and Subqueries
-- Name: Adeniji Justice Adeyemi   Matric: VUG/SEN/24/11401

USE sen307_11401;


-- Task 1: Students enrolled in each course (including courses with zero students)
SELECT c.course_title, COUNT(e.student_id) AS total_students
FROM Course c
LEFT JOIN Enrolment e ON c.course_id = e.course_id
GROUP BY c.course_id, c.course_title
ORDER BY total_students DESC, c.course_title;
-- Explanation: LEFT JOIN keeps every course, even one with no enrolments.
-- GROUP BY puts the rows of each course into one group and COUNT(e.student_id)
-- counts the students in it. ORDER BY ... DESC lists the busiest course first.
-- Why 0 and not 1 for an empty course: for a course with no enrolments the
-- LEFT JOIN still produces one row, but e.student_id is NULL in it. COUNT(column)
-- ignores NULLs, so the result is 0. COUNT(*) would count that row and give 1.


-- Task 2: Courses with more than N students (HAVING), thresholds 3, 5 and 7
-- Threshold 3
SELECT c.course_title, COUNT(e.student_id) AS total_students
FROM Course c
LEFT JOIN Enrolment e ON c.course_id = e.course_id
GROUP BY c.course_id, c.course_title
HAVING COUNT(e.student_id) > 3
ORDER BY total_students DESC, c.course_title;

-- Threshold 5
SELECT c.course_title, COUNT(e.student_id) AS total_students
FROM Course c
LEFT JOIN Enrolment e ON c.course_id = e.course_id
GROUP BY c.course_id, c.course_title
HAVING COUNT(e.student_id) > 5
ORDER BY total_students DESC, c.course_title;

-- Threshold 7
SELECT c.course_title, COUNT(e.student_id) AS total_students
FROM Course c
LEFT JOIN Enrolment e ON c.course_id = e.course_id
GROUP BY c.course_id, c.course_title
HAVING COUNT(e.student_id) > 7
ORDER BY total_students DESC, c.course_title;
-- Explanation: HAVING filters the groups after COUNT has been calculated, so it
-- can use an aggregate. WHERE could not be used here because it runs before
-- grouping. A higher threshold keeps fewer courses; with threshold 7 no course
-- qualifies, so the result is an empty set (that is the correct answer, not an error).


-- Task 3: Average number of courses per student (including students with zero courses)
-- Step 1: courses per student
SELECT s.student_id, s.full_name, COUNT(e.course_id) AS course_count
FROM Student s
LEFT JOIN Enrolment e ON s.student_id = e.student_id
GROUP BY s.student_id, s.full_name;

-- Step 2: wrap it and average the counts
SELECT ROUND(AVG(course_count), 2) AS avg_courses_per_student
FROM (
    SELECT s.student_id, COUNT(e.course_id) AS course_count
    FROM Student s
    LEFT JOIN Enrolment e ON s.student_id = e.student_id
    GROUP BY s.student_id
) AS per_student;
-- Explanation: The inner query counts the courses for every student. LEFT JOIN
-- makes sure students with no enrolments are still listed with a count of 0.
-- The outer query takes AVG of those counts and ROUND(..., 2) gives two
-- decimal places. Students with 0 courses pull the average down, which is the point.


-- Task 4 (non-correlated subquery): Students not enrolled in any course
SELECT student_id, matric_no, full_name
FROM Student
WHERE student_id NOT IN (SELECT student_id FROM Enrolment);
-- Explanation: The inner query returns the IDs of all students who appear in
-- Enrolment. It does not depend on the outer query, so it runs once. The outer
-- query keeps only the students whose ID is not in that list.
-- Comparison with Week 7, Task 3: it gives the same students as the LEFT JOIN
-- ... WHERE c.course_title IS NULL query, using a different technique.
-- Note: NOT IN returns nothing if the list contains a NULL. This is safe here
-- because Enrolment.student_id is NOT NULL.


-- Task 5 (correlated subquery): For each department, the student(s) with the
-- highest number of enrolments (ties allowed)
SELECT d.dept_name, s.full_name,
       (SELECT COUNT(*) FROM Enrolment e WHERE e.student_id = s.student_id) AS courses
FROM Student s
JOIN Department d ON s.dept_id = d.dept_id
WHERE (SELECT COUNT(*) FROM Enrolment e WHERE e.student_id = s.student_id)
    = (
        SELECT COUNT(e2.student_id)
        FROM Student s2
        LEFT JOIN Enrolment e2 ON s2.student_id = e2.student_id
        WHERE s2.dept_id = s.dept_id
        GROUP BY s2.student_id
        ORDER BY COUNT(e2.student_id) DESC
        LIMIT 1
    )
ORDER BY d.dept_name, s.full_name;
-- Explanation: For each student in the outer query, the first subquery counts
-- that student's enrolments. The last subquery is correlated: it uses s.dept_id
-- from the outer row, counts the enrolments of every student in the SAME
-- department, sorts the counts from highest to lowest and keeps the top one.
-- A student is returned only when their own count equals that department maximum.
-- Because the comparison is "=", students who tie for the highest count are all
-- returned. The subqueries run once per outer row, which is what makes this correlated.
