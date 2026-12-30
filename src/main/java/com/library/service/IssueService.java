package com.library.service;
import com.library.model.BookIssue;
import java.util.List;
public interface IssueService {
long issue(long bookId,long userId); 
long issueForMember(
    long bookId,
    long memberId,
    long librarianId
);
BookIssue returnBook(long issueId); 
BookIssue returnBook(long issueId,Long actorUserId); 
List<BookIssue> activeFor(long userId); 
List<BookIssue> historyFor(long userId); 
List<BookIssue> all(); 
List<BookIssue> overdue(); 
}
